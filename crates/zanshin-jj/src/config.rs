// SPDX-License-Identifier: MIT

//! The repo's effective jj config — the one layer stack every revset parse and the
//! `jj log` defaults are read from (Story 4.9).
//!
//! [`load`] rebuilds, per operation, the `StackedConfig` the jj CLI would have at v0.46.0
//! for this workspace, in the CLI's own order (`cli/src/config.rs:806-823`): jj-lib's
//! defaults, jj-cli's own default layers ([`CLI_DEFAULTS`], Story 9.54) and Zanshin's builtin
//! default layer ([`BUILTIN_CONFIG_TOML`]), the system
//! config (`/etc/jj`), the `EnvBase` layer, the user config (`JJ_CONFIG` or platform
//! discovery), the repo layer, the workspace layer, the `EnvOverrides` layer, finally flattened
//! through `jj_lib::config::resolve`. Nothing is cached — config files change externally and
//! the op-heads watcher does not cover them, so ADR-0002's re-resolve-per-operation rule
//! extends to config.
//!
//! The SAME stack is what a workspace is opened with (Story 9.27): [`user_settings_for`]
//! builds the `UserSettings` jj-lib signs commits and operations with from it, and
//! [`stack_fingerprint`] lets [`crate::Repo`] re-derive them when a file of the stack or
//! the environment changed — the CLI derives its settings per invocation.
//!
//! # Reads are side-effect-free — except the CLI's start-up fix-up (Story 9.37)
//!
//! Every READ path here — [`load`], [`load_for_workspace`], [`stack_fingerprint`],
//! [`user_settings_for`], the creation checks — is side-effect-free: no directory is created, no
//! file is written, no `config-id` is generated, nothing is migrated.
//!
//! The one exception is the secure-config fix-up the jj CLI runs at the start of EVERY command:
//! `load_secure_config` → jj-lib's `SecureConfig::maybe_load_config` for the repo layer, then the
//! workspace layer (`cli/src/config.rs:455-477`, `:593-601`, `:661-673` @ v0.46.0, called from
//! `cli_util.rs:4665-4669` / `:4712-4715` after the system and user layers loaded).
//! [`SecureLayer::fix_up`] calls that very function — never a re-implementation — so its on-disk
//! effects are the CLI's exactly: a legacy `.jj/repo/config.toml` / `.jj/workspace-config.toml`
//! is migrated into `<config_dir>/jj/{repos,workspaces}/<id>/` (on Unix the legacy file becomes a
//! symlink to the new one), a MOVED repo's `metadata.binpb` is re-pointed, a COPIED repo's config
//! is forked under a new id, a missing secure directory is regenerated. Each message jj-lib
//! returns — the CLI's `Warning:` line — becomes a [`crate::Warning`] whose kind is read off the
//! id file's state, never off the text. The fix-up runs only where Zanshin plays a CLI command's
//! start-up: [`crate::Repo::open_with_report`] (and so [`crate::Repo::open`]), the settings
//! refresh every precondition-running verb starts with, and the `config_*` verbs that take a
//! workspace root ([`fix_up_secure_config`] inside their start-up load; [`fix_up_layers`] for the
//! two `edit` halves, which refuse on no stack). Not the creation checks ([`check_startup_stack`],
//! [`user_settings_for_new_workspace`]: the new workspace has no `.jj/` yet, so the CLI's call is
//! a no-op there), not `config gc`, not the `&self` reads outside the precondition.
//!
//! Apart from that fix-up, everything that writes belongs to ONE writer family, built from the
//! same helpers: [`load_config_file`] / [`save_config_file`] (`ConfigFile::load_or_empty` /
//! `save`, a `toml_edit` round trip that keeps comments and formatting) and one create-mode
//! secure resolver, [`SecureLayer::create_path`] (`SecureConfig::load_config`, which creates the
//! secure directory, `metadata.binpb` and an id file when none exists). Its members:
//!
//! - the general config surface of Story 9.28 (`config_cmd.rs`: `jj config set` / `unset` /
//!   `edit` / `path` for the user, repo and workspace scope), which selects its file with the
//!   CLI's `edit_config_file` rule — the existing files of the scope, else the CLI's new-file
//!   default ([`user_config_candidates`]' first entry, or the create-forced secure file).
//!   One exception to the shared save: `edit`'s write half (`config_file_write`) stores the
//!   validated text VERBATIM with `fs::write`, as the user's own editor does in the CLI — not
//!   through a [`save_config_file`] round trip, so a change to that helper does not reach it;
//! - [`remove_remote_from_repo_config`] and [`rename_remote_in_repo_config`], called by
//!   [`crate::Repo::git_remote_remove`] / [`crate::Repo::git_remote_rename`] — the two remote
//!   verbs whose CLI counterparts rewrite the repo-level file
//!   (`cli/src/commands/git/mod.rs:195-262` @ v0.46.0). They make exactly the CLI's two edits
//!   and NEVER create a file: the CLI resolves theirs through `existing_repo_config_file`, which
//!   yields nothing when no repo layer was loaded, so the path here is the READ side's
//!   [`SecureLayer::resolved_path`] filtered by existence ([`existing_repo_config_file`]) and
//!   read and write address the same file by construction. `git remote add`/`set-url` write
//!   no config at all;
//! - [`set_trunk_alias`], called by `convert.rs` for the `trunk()` alias `jj git init`'s
//!   External branch writes (`write_repo_presets`, `cli/src/commands/git/mod.rs:156-193` @
//!   v0.46.0). It MAY create the repo-level file, because its CLI counterpart resolves through
//!   the create-FORCING `repo_config_path` ([`new_repo_config_file`] here): `jj git init`
//!   legitimately brings the repo layer into being, whereas `jj git remote remove` on a repo
//!   that has no repo config must leave the user with no repo config.
//!
//! The remote writers take an ALREADY-LOADED [`ConfigFile`], never a path: the CLI's
//! `existing_repo_config_file` wraps a layer its process loaded at start-up, so a repo config
//! that cannot be read or parsed makes the CLI fail before it mutates anything. Loading here
//! too — in [`existing_repo_config_file`], before the caller opens its transaction — is what
//! reproduces that end state.
//!
//! # WHY: by hand for READS, `SecureConfig` for the fix-up and the CREATES
//!
//! `SecureConfig::maybe_load_config` WRITES (see above) and needs a `&mut ChaCha20Rng`, so the
//! READ paths resolve the `config-id` → path indirection by hand ([`secure_config_path`]): read
//! the id, join the path. Once the start-up fix-up has run, that is exactly the file the CLI
//! reads. Between an external change (a repo copied, a secure directory deleted) and the next
//! fix-up — the next open, precondition-running verb or root-taking config verb — a read-only
//! accessor ([`crate::Repo::log_defaults`], …) sees the state before the fix-up, as a CLI
//! command that has not started yet would.
//!
//! [`SecureLayer::fix_up`] and [`SecureLayer::create_path`] are the only callers of
//! `SecureConfig`. The create calls `load_config` deliberately: it runs only from a WRITE the CLI
//! performs through the same create-forcing call (a conversion writing the repo into being, a
//! `config set`/`unset`/`edit`/`path` at repo or workspace scope), and calling jj-lib reproduces
//! that layout exactly — the `<root>/<id>/` directory, the `metadata.binpb`, and the atomic
//! `.jj/repo/config-id` write — without re-implementing `config-id` generation. Writing the
//! legacy `.jj/repo/config.toml` instead would be read correctly by both tools but would leave
//! the CLI to MIGRATE it on its next run (a new secure directory, a symlink where the file was,
//! a `Warning:` line), i.e. a different on-disk end state than `jj git init` produces.
//!
//! # The environment layers, and what is still absent
//!
//! The `EnvBase` and `EnvOverrides` layers are ported key for key from the CLI's
//! `env_base_layer` / `env_overrides_layer` (`cli/src/config.rs:829-912` @ v0.46.0):
//! `operation.hostname`/`operation.username` from `whoami` (the CLI's own crate, `$USER` as
//! the username fallback), `NO_COLOR` → `ui.color`, `VISUAL`/`EDITOR` → `ui.editor`, and the
//! `JJ_USER`, `JJ_EMAIL`, `JJ_TIMESTAMP`, `JJ_RANDOMNESS_SEED`, `JJ_OP_TIMESTAMP`,
//! `JJ_OP_HOSTNAME`, `JJ_OP_USERNAME`, `JJ_EDITOR` and `JJ_PAGER` overrides. The `ui.*` keys
//! have no consumer here; they are carried for layer parity, so the stack a future config
//! listing shows is the CLI's. jj reads identity from this stack ONLY — there is no
//! `.gitconfig` fallback to port.
//!
//! Every environment value the stack reads — `HOME`, `XDG_CONFIG_HOME`, `JJ_CONFIG`, the two
//! env layers' variables, the `--when.env` context — comes from ONE snapshot taken through
//! `crate::environment` (Story 9.36): the login shell's environment once the app adopted it at
//! start-up, else the process's. A Zanshin launched from Finder therefore resolves the stack a
//! terminal `jj` would.
//!
//! Still absent: the `--config`/`--config-file` command-line layer (Zanshin has no CLI args).
//! Every resolved stack goes through `jj_lib::config::migrate` with the CLI's
//! `default_config_migrations()` (`cli/src/config.rs:980-1074` @ v0.47.1), as the CLI's
//! `run_internal` migrates after every resolution: two rules, `fix.tools.<name>.line-range-arg` →
//! `line-range-args` (to be removed in jj 0.51) and `git.sign-on-push` →
//! `revsets.git-sign-on-push` (to be removed in jj 0.52), their descriptions the start of a call's
//! `jj.config_deprecated` warnings. Re-check it at every pin bump, together with
//! `maybe_migrate_legacy_config`'s TODO (jj 0.49 is to stop
//! migrating the legacy files automatically and only warn). `resolve` runs with the CLI command
//! the call plays (Story 9.41, [`crate::cli_command`]): every verb, creation path, config verb
//! and named read passes its table name (`"describe"`, `"git init"`, `"config set"`, …) through
//! [`resolve_raw`], so `--when.commands` scopes match as in the CLI; a call no CLI command
//! corresponds to resolves with none, the state the CLI itself is in before a subcommand is
//! known. `--when.hostnames` scopes match against `whoami::hostname()`, exactly as in the CLI.

use std::collections::{BTreeMap, HashMap};
use std::ffi::{OsStr, OsString};
use std::path::{Path, PathBuf};
use std::sync::{Arc, LazyLock};
use std::time::SystemTime;

use jj_lib::backend::{BackendInitError, BackendLoadError};
use jj_lib::config::{
    resolve, ConfigFile, ConfigGetError, ConfigGetResultExt as _, ConfigLayer, ConfigLoadError,
    ConfigMigrateLayerError, ConfigMigrationRule, ConfigNamePathBuf, ConfigResolutionContext, ConfigSource,
    ConfigValue, StackedConfig,
};
use jj_lib::ref_name::RemoteRefSymbolBuf;
use jj_lib::secure_config::{self, SecureConfig, SecureConfigError};
use jj_lib::settings::UserSettings;
use jj_lib::store_factories::StoreLoadError;
use jj_lib::workspace::{Workspace, WorkspaceInitError, WorkspaceLoadError, WorkspaceLoader};
use rand_chacha::rand_core::SeedableRng as _;
use rand_chacha::ChaCha20Rng;

use crate::cli_command::CliCommand;
use crate::config_fault::{self, ConfigFault};
use crate::{ConfigScope, Repo};

/// Zanshin's builtin default config layer — the lowest layer of the stack, and the one a
/// user's `[revset-aliases]` or `[revsets]` entry overrides.
///
/// The `[revsets] log-graph-prioritize` value and the `[revset-aliases]` table are verbatim from
/// `cli/src/config/revsets.toml` at v0.46.0, minus `builtin_log()`, which (with `revsets.log`)
/// reaches the stack through [`CLI_DEFAULTS`];
/// `ui.log-synthetic-elided-nodes` is verbatim from `cli/src/config/misc.toml:44` and
/// `ui.conflict-marker-style` from `cli/src/config/misc.toml:45` (Story 9.4 — the style
/// `file show` materializes a conflicted file with); `snapshot.max-new-file-size` and
/// `snapshot.auto-track` are verbatim from `cli/src/config/misc.toml:60-61` (Story 9.22 — the
/// snapshot options `file track`/`file untrack` build; jj-lib's own `config/misc.toml` has
/// neither, so without them the keys would be missing, not defaulted); `git.colocate` is
/// verbatim from `cli/src/config/misc.toml:27-28` (Story 9.23 — `workspace add`'s default Git
/// worktree decision; jj-lib has no default for it either); `split.legacy-bookmark-behavior` is
/// verbatim from `cli/src/config/misc.toml:64-68` (Story 9.15 — where `split` leaves the target's
/// bookmarks; jj-lib has no default for it either); the `[experimental-advance-branches]` table
/// (`enabled-branches = []`, `disabled-branches = []`) is verbatim from
/// `cli/src/config/misc.toml:20-22` (Story 9.49 — the bookmarks `commit` advances; an empty
/// `enabled-branches` is the feature off, and jj-lib has no default for either key). Story 9.20
/// adds the rest of the CLI's `[git]` table — `object-hash`, `private-commits` and
/// `track-default-bookmark-on-clone`, verbatim from `cli/src/config/misc.toml:29-31` @ v0.47.1
/// (init and clone's object hash, push's commit checks, clone's tracked default bookmark) — and
/// `revsets.git-push` and `revsets.git-sign-on-push` from `cli/src/config/revsets.toml:8-9` @
/// v0.47.1 (push's default targets and the commits a push signs); jj-lib has a default for none of
/// them. The template defaults are NOT here: they are taken from jj-cli
/// itself ([`CLI_DEFAULTS`], Stories 9.51 and 9.54).
///
/// Every jj-cli default layer sits BELOW this one, so each key here repeats a jj-cli default with
/// the same value. The layer stays as the record of which defaults Zanshin's verbs read.
/// `revsets.log` is not here: jj-cli's `log = "builtin_log()"` and its `builtin_log()` alias
/// reach the stack with [`CLI_DEFAULTS`], so a user who redefines `builtin_log()` changes the log
/// revset, as in the CLI.
///
/// # WHY: a config layer, not a Rust table
///
/// The CLI has no special path for its builtins — they are simply the lowest config layer,
/// and its alias loader walks every layer lowest-first (`cli/src/config.rs:930-981`), so an
/// override works by (name, arity): a user's `trunk()` REPLACES the builtin `trunk()`, while
/// a user's `trunk(x)` ADDS an overload and leaves `trunk()` alone. Reproducing that needs
/// one insertion path over layered config; a hardcoded array plus a config pass would get
/// the arity semantics wrong.
///
/// The CLI's other `[revsets]` keys (`arrange`, `converge`, `fix`, `run`, `sign`,
/// `op-diff-changes-in`, `simplify-parents`, `bookmark-advance-*`) are not copied here; they reach
/// the stack with the rest of jj-cli's defaults ([`CLI_DEFAULTS`]) — which is where the verbs that
/// consume one (`arrange`, `fix`, `simplify-parents`) read their default — so `config get` /
/// `config list --include-defaults` and a template's `config()` see them as the CLI does (Ralph,
/// 2026-10-20: the defaults the CLI shows are the defaults Zanshin shows).
const BUILTIN_CONFIG_TOML: &str = r#"
[revsets]
git-push = "remote_bookmarks(remote=exact:remote)..@"
git-sign-on-push = "none()"
log-graph-prioritize = "present(@)"

[ui]
log-synthetic-elided-nodes = true
conflict-marker-style = "diff"

[snapshot]
max-new-file-size = "1MiB"
auto-track = "all()"
auto-update-stale = false

[git]
colocate = true
object-hash = "sha1"
private-commits = "none()"
track-default-bookmark-on-clone = true

[experimental-advance-branches]
enabled-branches = []
disabled-branches = []

# TODO: https://github.com/jj-vcs/jj/issues/3419 - Remove when fully deprecated.
# The behavior when this flag is set to false is experimental and may be changed
# in the future.
[split]
legacy-bookmark-behavior = true

[revset-aliases]
# trunk() can be overridden as '<bookmark>@<remote>'.
'trunk()' = '''
latest(
  remote_bookmarks(exact:"main", exact:"origin") |
  remote_bookmarks(exact:"master", exact:"origin") |
  remote_bookmarks(exact:"trunk", exact:"origin") |
  remote_bookmarks(exact:"main", exact:"upstream") |
  remote_bookmarks(exact:"master", exact:"upstream") |
  remote_bookmarks(exact:"trunk", exact:"upstream") |
  root()
)
'''

# If immutable_heads() failed to evaluate, many jj commands wouldn't work. Use
# present(expr) if symbols in expr might not always exist.
'builtin_immutable_heads()' = '''
trunk() | tags() | untracked_remote_bookmarks() | untracked_remote_tags()
'''
'immutable_heads()' = 'builtin_immutable_heads()'
'immutable()' = '::(immutable_heads() | root())'
'mutable()' = '~immutable()'

'visible()' = '::visible_heads()'
'hidden()' = '~visible()'
"#;

/// jj-cli's own default layers (`jj_cli::config::default_config_layers`, `cli/src/config.rs:860-879`
/// @ v0.46.0) — colors, hints, merge tools, misc, revsets, templates and the platform layer, each a
/// [`ConfigSource::Default`] layer, verbatim by construction so they move with the pin (Stories
/// 9.51, 9.54). [`load_raw`] puts them right after jj-lib's defaults and BELOW
/// [`BUILTIN_CONFIG_TOML`]: the template engine reads its aliases, `templates.*` keys and diff
/// options from them, and a template's `config("<name>")`, `config get` and `config list
/// --include-defaults` see every CLI default (`config("ui.color")` renders `auto`).
///
/// Built once per process: the result is static, and every config load would otherwise re-parse
/// all of jj-cli's default TOML.
static CLI_DEFAULTS: LazyLock<Vec<Arc<ConfigLayer>>> = LazyLock::new(|| {
    jj_cli::config::default_config_layers()
        .into_iter()
        .map(Arc::new)
        .collect()
});

/// Length of a `config-id` in ASCII hex characters (`jj_lib::secure_config`'s
/// `CONFIG_ID_BYTES * 2` at v0.42.0).
const CONFIG_ID_HEX_LEN: usize = 20;

/// The `trunk()` alias's config name path, verbatim from
/// `cli/src/commands/git/mod.rs:133` @ v0.46.0.
///
/// A `[&str; N]` array, never the dotted string `"revset-aliases.trunk()"`: the alias name
/// contains `(` and `)`, so the dotted spelling would be re-split in the wrong places.
const TRUNK_CONFIG_NAME: [&str; 2] = ["revset-aliases", "trunk()"];

/// Errors from reading the repo's effective jj config — or, for the two repo-config
/// writers below, from writing the repo-level file back.
#[derive(Debug, thiserror::Error)]
pub enum ConfigError {
    /// A config file could not be read, parsed or written back, a `config-id` is malformed,
    /// or a config value has the wrong type. The offending config key is in `reason`, the file
    /// path in `reason` or in `hints`.
    #[error("config error: {reason}")]
    Load {
        /// The CLI's text: it names the key, or the path in a read error's "Cannot access <path>"
        /// cause; a parse or wrong-typed value's file is in `hints`.
        reason: String,
        /// The jj CLI's hint lines for this fault, verbatim and in the CLI's order: a
        /// `remotes.<name>.*` pattern that does not parse, and a fault in a known config file
        /// (a wrong-typed value, a TOML parse error, a failed migration, a non-table alias
        /// table — "Check the config file: <path>"); empty otherwise.
        hints: Vec<String>,
        /// The setting or the file at fault, when one is known.
        fault: Option<Box<ConfigFault>>,
    },
}

/// The effective `jj log` defaults of a repo — what the user's own CLI would apply.
///
/// Offered as pre-fills for [`Repo::walk_graph`]'s pass-through parameters (FR-JJ-17);
/// nothing in this crate applies them silently.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LogDefaults {
    /// `revsets.log` — the revset `jj log` shows without `-r`.
    pub log: String,
    /// `revsets.log-graph-prioritize` — the branch emitted first.
    pub log_graph_prioritize: String,
    /// `revsets.short-prefixes` — the shortest-prefix disambiguation set. Falls back to
    /// [`LogDefaults::log`] when the key is ABSENT; an explicit empty string means
    /// "disambiguation disabled" and is returned verbatim.
    pub short_prefixes: String,
    /// `ui.log-synthetic-elided-nodes` — render elided ancestry as synthetic rows.
    pub synthetic_elided: bool,
}

/// `err` as the CLI prints it without its label: its Display, then its sources as `Caused by:`
/// lines — the body of `user_error` / `config_error` / `internal_error` (`print_error_sources`,
/// `cli/src/command_error.rs` @ v0.47.0).
pub(crate) fn error_text(err: &(dyn std::error::Error + 'static)) -> String {
    let mut lines = vec![err.to_string()];
    lines.extend(crate::warning::caused_by(err.source()));
    lines.join("\n")
}

/// `message`, then `err` and its sources as `Caused by:` lines — the body of the CLI's
/// `*_with_message` errors (`cli/src/command_error.rs` @ v0.47.0).
pub(crate) fn message_text(message: &str, err: &(dyn std::error::Error + 'static)) -> String {
    let mut lines = vec![message.to_owned()];
    lines.extend(crate::warning::caused_by(Some(err)));
    lines.join("\n")
}

/// The CLI's message for a `SecureConfigError` (`From<SecureConfigError>`,
/// `cli/src/command_error.rs:951-955` @ v0.47.0).
const SECURE_CONFIG_FAILED: &str = "Failed to determine the secure config for a repo";

/// The CLI's hint for a config fault whose file is known: `Check the config file: <path>`
/// (`cli/src/command_error.rs:415-447,1000-1007` @ v0.47.0); none without a path.
pub(crate) fn check_file_hint(source_path: Option<&Path>) -> Vec<String> {
    source_path
        .map(|path| format!("Check the config file: {}", path.display()))
        .into_iter()
        .collect()
}

/// A load/parse failure as the CLI's `Config error:` text without the label ([`error_text`]):
/// the path is in the parse error's hint or in a read error's "Cannot access <path>" cause. A
/// parse error carries the CLI's hint naming the file it is in (for a directory layer, the file
/// inside it) and that file as its fault; a read error neither.
fn file_error(err: &ConfigLoadError) -> ConfigError {
    let source_path = match err {
        ConfigLoadError::Parse { source_path, .. } => source_path.as_deref(),
        ConfigLoadError::Read(_) => None,
    };
    ConfigError::Load {
        reason: error_text(err),
        hints: check_file_hint(source_path),
        fault: source_path.map(|path| config_fault::of_file(path.to_owned())),
    }
}

/// A lookup failure as the CLI's `Config error:` text without the label ([`error_text`]):
/// `ConfigGetError`'s Display (it names the config key), then its sources. A wrong-typed value
/// from a file carries the CLI's hint naming that file.
pub(crate) fn value_error(err: &ConfigGetError) -> ConfigError {
    ConfigError::Load {
        reason: error_text(err),
        hints: value_hint(err).into_iter().collect(),
        fault: config_fault::of_type(err),
    }
}

/// The CLI's `config_get_error_hint` (`cli/src/command_error.rs:1007-1014` @ v0.48.0).
pub(crate) fn value_hint(err: &ConfigGetError) -> Option<String> {
    match err {
        ConfigGetError::Type { source_path, .. } => check_file_hint(source_path.as_deref()).pop(),
        ConfigGetError::NotFound { .. } => None,
    }
}

/// A lookup failure of a key jj-lib reads at workspace load, with no hint: the CLI fails at that
/// load first and reports its own failure there (`map_workspace_load_error`,
/// `cli/src/cli_util.rs:3026` @ v0.47.0) — never "Check the config file". Zanshin reaches it
/// only when the file changed after the open.
fn workspace_value_error(err: &ConfigGetError) -> ConfigError {
    ConfigError::Load {
        reason: error_text(err),
        hints: Vec::new(),
        fault: config_fault::of_type(err),
    }
}

/// Process-level inputs of the layer stack, snapshotted once per [`load`].
///
/// Split out so [`load_with`], the path-selection helpers and the config verbs
/// (`config_cmd.rs`, Story 9.28) are testable without touching the process environment.
pub(crate) struct ConfigEnv {
    /// The platform config dir (`<config_dir>`), e.g. `~/.config`.
    pub(crate) config_dir: Option<PathBuf>,
    /// Canonicalized `$HOME`.
    pub(crate) home_dir: Option<PathBuf>,
    /// `JJ_CONFIG` — `Some` even when empty, which is how the CLI disables discovery.
    pub(crate) jj_config: Option<OsString>,
    /// Environment snapshot for `--when.env` scope resolution and the two env layers.
    pub(crate) environment: HashMap<String, String>,
    /// The system config dir, `/etc` on Unix (`cli/src/config.rs:377-381`).
    pub(crate) system_config_dir: Option<PathBuf>,
    /// `whoami::hostname()` — the `EnvBase` `operation.hostname` and the `--when.hostnames`
    /// resolution context.
    pub(crate) hostname: Option<String>,
    /// `whoami::username()`, falling back to `$USER` — the `EnvBase` `operation.username`.
    pub(crate) username: Option<String>,
}

impl ConfigEnv {
    /// Snapshots the environment the way `ConfigEnv::from_environment`
    /// (`cli/src/config.rs:370-423` @ v0.46.0) does — from ONE snapshot of the environment the
    /// crate's reads see: the login shell's once adopted (Story 9.36), else the process's.
    pub(crate) fn from_env() -> Self {
        Self::from_vars(
            &crate::environment::snapshot(),
            whoami::hostname().ok(),
            whoami::username().ok(),
        )
    }

    /// [`ConfigEnv::from_env`] over an explicit environment and explicit `whoami` values.
    fn from_vars(vars: &crate::environment::EnvMap, hostname: Option<String>, username: Option<String>) -> Self {
        let var = |name: &str| vars.get(OsStr::new(name));
        let home_dir = var("HOME").map(PathBuf::from).map(|d| {
            // WHY: the CLI canonicalizes $HOME (dunce::canonicalize, == std::fs::canonicalize
            // on Unix) because it may be a symlink and `--when.repositories` compares paths.
            std::fs::canonicalize(&d).unwrap_or(d)
        });
        let xdg = var("XDG_CONFIG_HOME").map(PathBuf::from);
        // WHY: only the UTF-8 pairs — the CLI's own filter (`cli/src/config.rs:393-400` @
        // v0.46.0) silently drops a non-Unicode variable rather than panicking like `vars()`.
        let environment: HashMap<String, String> = vars
            .iter()
            .filter_map(|(k, v)| Some((k.to_str()?.to_owned(), v.to_str()?.to_owned())))
            .collect();
        Self {
            config_dir: platform_config_dir(xdg.as_deref(), home_dir.as_deref()),
            // WHY UTF-8-or-unset: the CLI reads `JJ_CONFIG` as a UTF-8 `var(..).ok()`
            // (`cli/src/config.rs:390` @ v0.46.0), so a non-UTF-8 value counts as UNSET there
            // (system layer + discovery on).
            jj_config: var("JJ_CONFIG").filter(|v| v.to_str().is_some()).cloned(),
            system_config_dir: Some(PathBuf::from("/etc")),
            hostname,
            // WHY the `$USER` fallback: the CLI's own (`env_base_layer`), for libcs whose
            // `getpwuid()` does not fully support nsswitch.
            username: username.or_else(|| environment.get("USER").cloned()),
            environment,
            home_dir,
        }
    }

    /// `<config_dir>/jj` — the root the secure per-repo/per-workspace config dirs hang off.
    pub(crate) fn root_config_dir(&self) -> Option<PathBuf> {
        self.config_dir.as_ref().map(|d| d.join("jj"))
    }

    /// `JJ_RANDOMNESS_SEED` as the CLI's config-id RNG reads it: a `u64`, ignored when it
    /// does not parse (`cli/src/config.rs:411-417`).
    pub(crate) fn randomness_seed(&self) -> Option<u64> {
        self.environment.get("JJ_RANDOMNESS_SEED").and_then(|s| s.parse().ok())
    }

    /// One environment variable, as a config value.
    fn var(&self, name: &str) -> Option<ConfigValue> {
        self.environment.get(name).map(|v| ConfigValue::from(v.as_str()))
    }
}

/// The platform config dir on this macOS-only project.
///
/// # WHY: five lines instead of a dependency
///
/// The CLI uses `etcetera::choose_base_strategy()`, which maps macOS to the XDG strategy:
/// `$XDG_CONFIG_HOME` when it is an absolute path, otherwise `$HOME/.config`. Zanshin is
/// macOS-only (Windows/Linux are explicit non-goals), so the whole strategy collapses to
/// this rule and a new crate would buy nothing.
fn platform_config_dir(xdg_config_home: Option<&Path>, home_dir: Option<&Path>) -> Option<PathBuf> {
    match xdg_config_home {
        Some(dir) if dir.is_absolute() => Some(dir.to_owned()),
        _ => home_dir.map(|home| home.join(".config")),
    }
}

/// Candidate user-config paths in ascending precedence, mirroring
/// `UnresolvedConfigEnv::resolve` (`cli/src/config.rs:288-331`).
///
/// `jj_config` being `Some` — INCLUDING the empty string — replaces discovery entirely;
/// that is the CLI's documented way to disable the user's config, and it is what the test
/// suite pins. Non-existent candidates are dropped by [`add_user_layers`], exactly as the
/// CLI's `existing_user_config_paths` filter does.
fn user_config_paths(jj_config: Option<&OsStr>, config_dir: Option<&Path>, home_dir: Option<&Path>) -> Vec<PathBuf> {
    if let Some(paths) = jj_config {
        return crate::environment::split_paths(paths)
            .filter(|path| !path.as_os_str().is_empty())
            .collect();
    }
    let mut paths = Vec::new();
    if let Some(home) = home_dir {
        paths.push(home.join(".jjconfig.toml"));
    }
    if let Some(dir) = config_dir {
        paths.push(dir.join("jj").join("config.toml"));
        paths.push(dir.join("jj").join("conf.d"));
    }
    paths
}

/// True iff `id` is exactly [`CONFIG_ID_HEX_LEN`] ASCII hex characters — jj-lib's own
/// `config-id` validity rule (`secure_config.rs:340-344`, which does NOT trim whitespace,
/// so a trailing newline makes the id invalid).
fn is_valid_config_id(id: &str) -> bool {
    id.len() == CONFIG_ID_HEX_LEN && id.chars().all(|c| c.is_ascii_hexdigit())
}

/// Resolves the path of a secure (repo or workspace) config file WITHOUT writing anything.
///
/// `dir` is the directory holding the id file (`.jj/repo` for a repo, `.jj` for a
/// workspace), `root_config_dir` the `<config_dir>/jj/{repos,workspaces}` directory. Read
/// order mirrors `SecureConfig::maybe_load_config` minus its side effects: a valid
/// `config-id` selects `<root_config_dir>/<id>/config.toml`; an absent id file falls back
/// to the legacy file in `dir`. A `<config_dir>` that cannot be determined skips the layer
/// entirely, as `ConfigEnv::load_secure_config` does.
///
/// The returned path may not exist; the caller filters.
fn secure_config_path(
    dir: &Path,
    id_file_name: &str,
    legacy_file_name: &str,
    root_config_dir: Option<&Path>,
) -> Result<Option<PathBuf>, ConfigError> {
    let Some(root) = root_config_dir else {
        return Ok(None);
    };
    let id_path = dir.join(id_file_name);
    match std::fs::read_to_string(&id_path) {
        Ok(id) if is_valid_config_id(&id) => Ok(Some(root.join(id).join("config.toml"))),
        Ok(_) => Err(ConfigError::Load {
            reason: format!(
                "{}: invalid config ID (expected {CONFIG_ID_HEX_LEN} ASCII hex characters)",
                id_path.display()
            ),
            hints: Vec::new(),
            fault: None,
        }),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(Some(dir.join(legacy_file_name))),
        Err(e) => Err(ConfigError::Load {
            reason: format!("{}: {e}", id_path.display()),
            hints: Vec::new(),
            fault: None,
        }),
    }
}

/// Candidate system-config paths, mirroring `UnresolvedConfigEnv::resolve_system`
/// (`cli/src/config.rs:338-349` @ v0.46.0): `<system>/jj/config.toml` then `<system>/jj/conf.d`
/// — and NOTHING when `JJ_CONFIG` is set, empty included, which is how the test suite (and a
/// user) opts out of every file outside the repo.
fn system_config_paths(system_config_dir: Option<&Path>, jj_config: Option<&OsStr>) -> Vec<PathBuf> {
    match (system_config_dir, jj_config) {
        (Some(dir), None) => vec![dir.join("jj").join("config.toml"), dir.join("jj").join("conf.d")],
        _ => Vec::new(),
    }
}

/// The user-config candidates of `env`, in ascending precedence.
fn env_user_config_paths(env: &ConfigEnv) -> Vec<PathBuf> {
    user_config_paths(
        env.jj_config.as_deref(),
        env.config_dir.as_deref(),
        env.home_dir.as_deref(),
    )
}

/// The user-config paths EXACTLY as the CLI lists them for `jj config path --user` and picks
/// the new-file default from — `UnresolvedConfigEnv::resolve_user` (`cli/src/config.rs:293-336`
/// @ v0.46.0), existence checks included (Story 9.28).
///
/// Differs from [`user_config_paths`] only for NON-existent discovery candidates: `~/.jjconfig.toml`
/// is listed only when it exists (or no `<config_dir>` is known), `<config_dir>/jj/config.toml`
/// always ("the default config created if there's no user config"), `conf.d` only when it
/// exists. `JJ_CONFIG` entries are listed as given, existing or not. For every EXISTING path
/// the two lists agree, so the read side is unaffected.
pub(crate) fn user_config_candidates(env: &ConfigEnv) -> Vec<PathBuf> {
    if env.jj_config.is_some() {
        return env_user_config_paths(env);
    }
    let home = env.home_dir.as_ref().map(|h| h.join(".jjconfig.toml"));
    let platform = env.config_dir.as_ref().map(|d| d.join("jj").join("config.toml"));
    let conf_d = env.config_dir.as_ref().map(|d| d.join("jj").join("conf.d"));
    let mut paths: Vec<PathBuf> = home.filter(|p| p.exists() || platform.is_none()).into_iter().collect();
    paths.extend(platform);
    paths.extend(conf_d.filter(|p| p.exists()));
    paths
}

/// The existing user config FILES, expanded exactly as [`add_path_layers`] loads them: an
/// existing file is itself, an existing directory its sorted `*.toml` files (Story 9.28).
///
/// This is the file list behind the CLI's `user_config_files` — one per raw `User` layer — but
/// enumerated WITHOUT parsing, so a broken file is still a candidate the GUI can open and
/// repair (`jj config edit`'s role). An unreadable directory contributes nothing here; the
/// stack load names it.
pub(crate) fn user_edit_candidates(env: &ConfigEnv) -> Vec<PathBuf> {
    existing_files(env_user_config_paths(env))
}

/// The scope whose Config file page edits `path`, a file of the loaded stack: the first user file,
/// or the repository's secure file. `None` for every other file, which no page opens. It picks the
/// files as `config_cmd`'s `select_file` does, but creates none.
pub(crate) fn edit_scope(env: &ConfigEnv, path: &Path) -> Option<ConfigScope> {
    if user_edit_candidates(env).first().is_some_and(|first| first == path) {
        return Some(ConfigScope::User);
    }
    let repos = env.root_config_dir()?.join("repos");
    path.starts_with(repos).then_some(ConfigScope::Repo)
}

/// The existing system config FILES, expanded like [`user_edit_candidates`] — the paths of the
/// CLI's loaded `System` layers, which `jj config set --file` may target (jj 0.45).
pub(crate) fn system_edit_candidates(env: &ConfigEnv) -> Vec<PathBuf> {
    existing_files(system_config_paths(
        env.system_config_dir.as_deref(),
        env.jj_config.as_deref(),
    ))
}

/// `paths` expanded as [`add_path_layers`] loads them, without parsing.
fn existing_files(paths: Vec<PathBuf>) -> Vec<PathBuf> {
    let mut files = Vec::new();
    for path in paths.into_iter().filter(|p| p.exists()) {
        if path.is_dir() {
            let mut entries: Vec<PathBuf> = std::fs::read_dir(&path)
                .into_iter()
                .flatten()
                .flatten()
                .map(|entry| entry.path())
                .filter(|p| p.is_file() && p.extension() == Some(OsStr::new("toml")))
                .collect();
            entries.sort_unstable();
            files.extend(entries);
        } else {
            files.push(path);
        }
    }
    files
}

/// `std::fs::create_dir_all`, but every directory it creates is `0700` — the CLI's own
/// `create_dir_all` (`cli/src/config.rs:266-277` @ v0.46.0), used for a new user config
/// file's parent.
pub(crate) fn create_private_dir_all(path: &Path) -> std::io::Result<()> {
    use std::os::unix::fs::DirBuilderExt as _;
    std::fs::DirBuilder::new().recursive(true).mode(0o700).create(path)
}

/// Adds the EXISTING candidates of `paths` as `source` layers, directories expanded like the
/// CLI's `reload_system_config` / `reload_user_config` (`cli/src/config.rs:428-438`,
/// `:516-526`).
fn add_path_layers(config: &mut StackedConfig, source: ConfigSource, paths: &[PathBuf]) -> Result<(), ConfigError> {
    for path in paths.iter().filter(|p| p.exists()) {
        if path.is_dir() {
            config.load_dir(source, path)
        } else {
            config.load_file(source, path)
        }
        .map_err(|e| file_error(&e))?;
    }
    Ok(())
}

const OP_HOSTNAME: &str = "operation.hostname";
const OP_USERNAME: &str = "operation.username";

/// Builds one environment layer from `(name, value)` pairs, skipping the absent values.
///
/// `set_value` only fails when a middle node of `name` is not a table or the target is a
/// non-inline table. In a fresh layer where none of these fixed keys is a prefix of another,
/// neither can happen — so the `?` below never fires. It goes through [`write_error`] for the
/// reason given there.
fn env_layer(
    source: ConfigSource,
    entries: Vec<(&'static str, Option<ConfigValue>)>,
) -> Result<ConfigLayer, ConfigError> {
    let mut layer = ConfigLayer::empty(source);
    for (name, value) in entries.into_iter().filter_map(|(name, value)| Some((name, value?))) {
        layer.set_value(name, value).map_err(write_error)?;
    }
    Ok(layer)
}

/// The CLI's `env_base_layer` (`cli/src/config.rs:829-858` @ v0.46.0): values config files
/// override.
///
/// `NO_COLOR` counts only when non-empty ("User-level configuration files … should override
/// `$NO_COLOR`", <https://no-color.org/>), `VISUAL` wins over `EDITOR`, and `$PAGER` is
/// deliberately NOT read — all three exactly as there.
fn env_base_layer(env: &ConfigEnv) -> Result<ConfigLayer, ConfigError> {
    let no_color = env.environment.get("NO_COLOR").filter(|v| !v.is_empty());
    env_layer(
        ConfigSource::EnvBase,
        vec![
            (OP_HOSTNAME, env.hostname.as_deref().map(ConfigValue::from)),
            (OP_USERNAME, env.username.as_deref().map(ConfigValue::from)),
            ("ui.color", no_color.map(|_| ConfigValue::from("never"))),
            ("ui.editor", env.var("VISUAL").or_else(|| env.var("EDITOR"))),
        ],
    )
}

/// The CLI's `env_overrides_layer` (`cli/src/config.rs:882-912` @ v0.46.0): values that
/// override every config file.
///
/// `JJ_RANDOMNESS_SEED` is written as an `i64` and dropped when it does not parse as one,
/// exactly as there.
fn env_overrides_layer(env: &ConfigEnv) -> Result<ConfigLayer, ConfigError> {
    let seed = env
        .environment
        .get("JJ_RANDOMNESS_SEED")
        .and_then(|s| s.parse::<i64>().ok());
    env_layer(
        ConfigSource::EnvOverrides,
        vec![
            ("user.name", env.var("JJ_USER")),
            ("user.email", env.var("JJ_EMAIL")),
            ("debug.commit-timestamp", env.var("JJ_TIMESTAMP")),
            ("debug.randomness-seed", seed.map(ConfigValue::from)),
            ("debug.operation-timestamp", env.var("JJ_OP_TIMESTAMP")),
            (OP_HOSTNAME, env.var("JJ_OP_HOSTNAME")),
            (OP_USERNAME, env.var("JJ_OP_USERNAME")),
            ("ui.editor", env.var("JJ_EDITOR")),
            ("ui.pager", env.var("JJ_PAGER")),
        ],
    )
}

/// Adds one secure-config layer (repo or workspace) if its file exists.
fn add_secure_layer(
    config: &mut StackedConfig,
    source: ConfigSource,
    dir: &Path,
    id_file_name: &str,
    legacy_file_name: &str,
    root_config_dir: Option<&Path>,
) -> Result<(), ConfigError> {
    let Some(path) = secure_config_path(dir, id_file_name, legacy_file_name, root_config_dir)? else {
        return Ok(());
    };
    if path.exists() {
        config.load_file(source, &path).map_err(|e| file_error(&e))?;
    }
    Ok(())
}

/// The repo (`.jj/repo`, already resolved through a secondary workspace's FILE indirection)
/// and the workspace root a stack is built for.
#[derive(Clone, Copy)]
pub(crate) struct WorkspacePaths<'a> {
    pub(crate) repo_path: &'a Path,
    pub(crate) workspace_root: &'a Path,
}

/// One secure (repo or workspace) layer: where its id file lives and which
/// `<config_dir>/jj/<kind>` root the id is joined onto.
pub(crate) struct SecureLayer {
    pub(crate) source: ConfigSource,
    /// The directory holding the id file: `.jj/repo` for the repo, `.jj` for the workspace.
    dir: PathBuf,
    id_file_name: &'static str,
    legacy_file_name: &'static str,
    root_config_dir: Option<PathBuf>,
    /// `SecureConfig::new_repo` or `new_workspace` — the create-mode resolver's constructor.
    new_secure: fn(PathBuf) -> SecureConfig,
}

impl SecureLayer {
    /// The repo layer of the repo dir `repo_dir`, whose ids join onto `repos_root`
    /// (`<config_dir>/jj/repos`).
    fn repo_at(repo_dir: PathBuf, repos_root: Option<PathBuf>) -> Self {
        Self {
            source: ConfigSource::Repo,
            dir: repo_dir,
            id_file_name: "config-id",
            legacy_file_name: "config.toml",
            root_config_dir: repos_root,
            new_secure: SecureConfig::new_repo,
        }
    }

    /// True iff this layer's id file (`config-id` / `workspace-config-id`) exists — i.e. the
    /// secure file is selected, not the legacy fallback.
    pub(crate) fn has_id_file(&self) -> bool {
        self.dir.join(self.id_file_name).exists()
    }

    /// The file this layer READS, resolved side-effect-free ([`secure_config_path`]); it may
    /// not exist.
    ///
    /// # Errors
    ///
    /// - [`ConfigError::Load`] — the id file is unreadable or malformed.
    pub(crate) fn resolved_path(&self) -> Result<Option<PathBuf>, ConfigError> {
        secure_config_path(
            &self.dir,
            self.id_file_name,
            self.legacy_file_name,
            self.root_config_dir.as_deref(),
        )
    }

    /// True iff the secure directory of `config_file` records ANOTHER, still existing
    /// repo/workspace dir than this layer's — a COPIED repo, which shares its original's id file
    /// and whose config `SecureConfig`'s next load forks (`handle_metadata_path`). Compared on
    /// canonical paths, so the same dir reached through a symlink is not a copy; a recorded dir
    /// that is gone (a MOVED repo: same file after the re-point) or an unreadable record is
    /// `false`. Side-effect-free.
    pub(crate) fn records_another_dir(&self, config_file: &Path) -> bool {
        let recorded = config_file
            .parent()
            .and_then(|dir| secure_config::read_metadata(dir).ok())
            .and_then(|metadata| {
                secure_config::metadata_path(&metadata)
                    .ok()
                    .flatten()
                    .map(Path::to_owned)
            });
        match (recorded.map(std::fs::canonicalize), std::fs::canonicalize(&self.dir)) {
            (Some(Ok(recorded)), Ok(dir)) => recorded != dir,
            _ => false,
        }
    }

    /// The file this layer's WRITERS address, CREATING the secure directory, `metadata.binpb`
    /// and the id file when missing and migrating a legacy file — `SecureConfig::load_config`,
    /// the CLI's create-forcing `repo_config_path` / `workspace_config_path`
    /// (`cli/src/config.rs:553-557`, `:624-633` @ v0.46.0). The `config.toml` itself is NOT
    /// created. `Ok(None)` iff no `<config_dir>` is known — then nothing is written. The RNG is
    /// [`secure_rng`]'s.
    ///
    /// # Errors
    ///
    /// - [`ConfigError::Load`] — the OS RNG failed, or the secure-config directory / id file
    ///   could not be read, created or written: the CLI's "Failed to determine the secure config
    ///   for a repo" with its causes.
    pub(crate) fn create_path(&self, randomness_seed: Option<u64>) -> Result<Option<PathBuf>, ConfigError> {
        let Some(root) = self.root_config_dir.as_deref() else {
            return Ok(None);
        };
        let loaded = (self.new_secure)(self.dir.clone())
            .load_config(&mut secure_rng(randomness_seed)?, root)
            .map_err(|e| secure_config_error(&e))?;
        Ok(loaded.config_file)
    }

    /// The CLI's start-up fix-up of this layer (Story 9.37): jj-lib's own
    /// `SecureConfig::maybe_load_config`, as `load_secure_config` calls it
    /// (`cli/src/config.rs:455-477` @ v0.46.0) — it migrates a legacy file, re-points a MOVED
    /// repo's metadata, forks a COPIED repo's config, regenerates a missing secure directory, or
    /// does nothing. Every message it returns lands in `sink` as a [`crate::Warning`], jj-lib's
    /// text verbatim. No `<config_dir>` known → nothing runs, as the CLI's `load_secure_config`
    /// then returns `None`.
    ///
    /// The kind is read off the id file's STATE, never off the message: no id file before →
    /// [`crate::WarningKind::ConfigMigrated`]; an id afterwards (the new `config.toml`'s directory
    /// name) that differs → [`crate::WarningKind::ConfigCopied`]; the same id →
    /// [`crate::WarningKind::ConfigRegenerated`].
    ///
    /// # Errors
    ///
    /// - [`ConfigError::Load`] — the id file is malformed or unreadable (the read side's
    ///   path-named refusal, checked BEFORE jj-lib runs, so nothing is written), or jj-lib failed:
    ///   the CLI's "Failed to determine the secure config for a repo" with its causes.
    pub(crate) fn fix_up(&self, rng: &mut ChaCha20Rng, sink: &mut Vec<crate::Warning>) -> Result<(), ConfigError> {
        let Some(root) = self.root_config_dir.as_deref() else {
            return Ok(());
        };
        self.resolved_path()?;
        let old_id = std::fs::read_to_string(self.dir.join(self.id_file_name)).ok();
        let loaded = (self.new_secure)(self.dir.clone())
            .maybe_load_config(rng, root)
            .map_err(|e| secure_config_error(&e))?;
        let new_id = loaded
            .config_file
            .as_deref()
            .and_then(Path::parent)
            .and_then(Path::file_name);
        for message in loaded.warnings {
            let kind = match old_id.as_deref() {
                None => crate::WarningKind::ConfigMigrated,
                Some(id) if Some(OsStr::new(id)) != new_id => crate::WarningKind::ConfigCopied,
                Some(_) => crate::WarningKind::ConfigRegenerated,
            };
            sink.push(crate::warning::local(kind, message));
        }
        Ok(())
    }
}

/// The `&mut ChaCha20Rng` `SecureConfig` draws new config ids from, seeded as the CLI seeds its
/// one `ConfigEnv.rng` (`cli/src/config.rs:415-421` @ v0.46.0): from `randomness_seed`
/// (`JJ_RANDOMNESS_SEED`) when set, else from the OS RNG — drawn here by hand, because
/// `rand::make_rng()`, what the CLI uses, `expect`s on OS-RNG failure and nothing reachable from
/// FFI may panic.
///
/// # Errors
///
/// - [`ConfigError::Load`] — the OS RNG failed.
fn secure_rng(randomness_seed: Option<u64>) -> Result<ChaCha20Rng, ConfigError> {
    if let Some(seed) = randomness_seed {
        return Ok(ChaCha20Rng::seed_from_u64(seed));
    }
    let mut seed = [0_u8; 32];
    getrandom::fill(&mut seed).map_err(write_error)?;
    Ok(ChaCha20Rng::from_seed(seed))
}

/// A `SecureConfigError` as the CLI's text without its label ([`SECURE_CONFIG_FAILED`]).
fn secure_config_error(err: &SecureConfigError) -> ConfigError {
    ConfigError::Load {
        reason: message_text(SECURE_CONFIG_FAILED, err),
        hints: Vec::new(),
        fault: None,
    }
}

/// The repo and workspace secure layers, in ascending precedence — the ONE description both
/// [`load_with`] and [`fingerprint_with`] walk, so the fingerprint can never miss a file the
/// stack reads — and the config verbs write (Story 9.28).
pub(crate) fn secure_layers(env: &ConfigEnv, paths: WorkspacePaths<'_>) -> [SecureLayer; 2] {
    let root = env.root_config_dir();
    [
        SecureLayer::repo_at(paths.repo_path.to_owned(), root.as_ref().map(|r| r.join("repos"))),
        SecureLayer {
            source: ConfigSource::Workspace,
            dir: paths.workspace_root.join(".jj"),
            id_file_name: "workspace-config-id",
            legacy_file_name: "workspace-config.toml",
            root_config_dir: root.as_ref().map(|r| r.join("workspaces")),
            new_secure: SecureConfig::new_workspace,
        },
    ]
}

/// Builds the resolved layer stack from an explicit environment, in the CLI's order
/// (`cli/src/config.rs:806-823` @ v0.46.0): Default → System → `EnvBase` → User → Repo →
/// Workspace → `EnvOverrides`.
///
/// `workspace` is `None` outside any workspace ([`check_startup_stack`]): the stack stops at
/// the user level and resolves with no repo/workspace path — the state the CLI starts up in
/// without a workspace. A CREATION path then passes the new workspace's paths
/// ([`user_settings_for_new_workspace`]). `command` is the CLI command the call plays
/// ([`crate::cli_command`]), for `--when.commands` scopes.
fn load_with(
    env: &ConfigEnv,
    workspace: Option<WorkspacePaths<'_>>,
    command: CliCommand,
) -> Result<StackedConfig, ConfigError> {
    load_with_migrated(env, workspace, command).map(|(config, _)| config)
}

/// [`load_with`] with the descriptions of the config migrations the stack went through.
fn load_with_migrated(
    env: &ConfigEnv,
    workspace: Option<WorkspacePaths<'_>>,
    command: CliCommand,
) -> Result<(StackedConfig, Deprecations), ConfigError> {
    resolve_raw(env, workspace, &load_raw(env, workspace, None)?, command)
}

/// The UNRESOLVED ("raw") stack [`load_with`] resolves — one layer per file, `--when` /
/// `[[--scope]]` blocks still in place: the CLI's `RawConfig`.
///
/// Side-effect-free with `fix_ups: None`. With a sink (and a workspace) it is the CLI's start-up
/// load (Story 9.37): each secure layer is FIXED UP ([`SecureLayer::fix_up`], one RNG for both
/// layers — the repo draws first) right before it loads, after the system and user layers — so a
/// broken system/user file refuses before any fix-up, and a broken repo file refuses after the
/// repo fix-up but before the workspace's. The warnings recorded before a failure stay in the
/// sink.
///
/// # Errors
///
/// - [`ConfigError::Load`] — a file is unreadable or not valid TOML, or a `config-id` is
///   malformed; the path is named. With a sink also: a fix-up failed.
pub(crate) fn load_raw(
    env: &ConfigEnv,
    workspace: Option<WorkspacePaths<'_>>,
    fix_ups: Option<&mut Vec<crate::Warning>>,
) -> Result<StackedConfig, ConfigError> {
    let mut config = StackedConfig::with_defaults();
    for layer in CLI_DEFAULTS.iter() {
        config.add_layer(Arc::clone(layer));
    }
    let builtin = ConfigLayer::parse(ConfigSource::Default, BUILTIN_CONFIG_TOML).map_err(write_error)?;
    config.add_layer(builtin);

    add_path_layers(
        &mut config,
        ConfigSource::System,
        &system_config_paths(env.system_config_dir.as_deref(), env.jj_config.as_deref()),
    )?;
    config.add_layer(env_base_layer(env)?);
    add_path_layers(&mut config, ConfigSource::User, &env_user_config_paths(env))?;
    let mut fix_ups = match (fix_ups, workspace) {
        (Some(sink), Some(_)) => Some((secure_rng(env.randomness_seed())?, sink)),
        _ => None,
    };
    for layer in workspace.map(|paths| secure_layers(env, paths)).into_iter().flatten() {
        if let Some((rng, sink)) = fix_ups.as_mut() {
            layer.fix_up(rng, sink)?;
        }
        add_secure_layer(
            &mut config,
            layer.source,
            &layer.dir,
            layer.id_file_name,
            layer.legacy_file_name,
            layer.root_config_dir.as_deref(),
        )?;
    }
    config.add_layer(env_overrides_layer(env)?);
    Ok(config)
}

/// The CLI's start-up secure-config fix-up for the workspace at `paths` (Story 9.37): the
/// start-up load of [`load_raw`] with a fix-up sink — so it runs in the CLI's order and refuses
/// where the CLI's start-up does. [`crate::Repo`] runs it before it fingerprints or derives its
/// settings, and resolves the returned raw (post-fix-up) stack for the call's command to decide
/// whether its settings still hold (Story 9.41).
///
/// # Errors
///
/// - [`ConfigError::Load`] — as [`load_raw`] with a sink.
pub(crate) fn fix_up_secure_config(
    env: &ConfigEnv,
    paths: WorkspacePaths<'_>,
    sink: &mut Vec<crate::Warning>,
) -> Result<StackedConfig, ConfigError> {
    load_raw(env, Some(paths), Some(sink))
}

/// The fix-up ALONE — both secure layers, repo first, one RNG — loading no config file: the two
/// `jj config edit` halves (`config_cmd.rs`), the CLI's repair path for a stack that does not
/// load, still start with it.
///
/// # Errors
///
/// - [`ConfigError::Load`] — as [`SecureLayer::fix_up`], or the OS RNG failed.
pub(crate) fn fix_up_layers(
    env: &ConfigEnv,
    paths: WorkspacePaths<'_>,
    sink: &mut Vec<crate::Warning>,
) -> Result<(), ConfigError> {
    let mut rng = secure_rng(env.randomness_seed())?;
    for layer in secure_layers(env, paths) {
        layer.fix_up(&mut rng, sink)?;
    }
    Ok(())
}

/// Flattens `--when` / `[[--scope]]` blocks of a [`load_raw`] stack — the CLI's
/// `resolve_config` (`cli/src/config.rs:746-756` @ v0.46.0) — then applies the CLI's config
/// migrations ([`migrate`], Story 9.9). Skipping the resolution would leave scoped tables
/// unflattened (their values silently missing) and keep layers the CLI drops.
///
/// `command` is the CLI's command name for `--when.commands` — the call's
/// [`crate::cli_command`] entry (Story 9.41); [`crate::cli_command::NO_COMMAND`] for a call no CLI
/// command corresponds to, a state the CLI itself produces before a subcommand is known. Returns
/// the descriptions of the migrations applied too — what the CLI prints as "Deprecated … config"
/// warnings ([`deprecation_warnings`]).
///
/// # Errors
///
/// - [`ConfigError::Load`] — a `--when` condition has the wrong type, or a migration failed.
pub(crate) fn resolve_raw(
    env: &ConfigEnv,
    workspace: Option<WorkspacePaths<'_>>,
    raw: &StackedConfig,
    command: CliCommand,
) -> Result<(StackedConfig, Deprecations), ConfigError> {
    // `--when.commit-backends`: read from the store's type file, before the repo is loaded, as the
    // CLI's `ConfigEnv::reset_repo_path` does (`cli/src/config.rs:544-546` @ v0.48.0).
    let commit_backend_name =
        workspace.and_then(|paths| jj_lib::store_factories::read_commit_backend_type(paths.repo_path).ok());
    let context = ConfigResolutionContext {
        home_dir: env.home_dir.as_deref(),
        repo_path: workspace.map(|paths| paths.repo_path),
        workspace_path: workspace.map(|paths| paths.workspace_root),
        commit_backend_name: commit_backend_name.as_deref(),
        command,
        hostname: env.hostname.as_deref().unwrap_or(""),
        environment: &env.environment,
    };
    let mut config = resolve(raw, &context).map_err(|e| value_error(&e))?;
    let deprecations = migrate(&mut config)?;
    Ok((config, deprecations))
}

/// Whether two resolved stacks are the same: as many layers, and each pair the same `Arc` or
/// equal in source, path and text (Story 9.41). jj-lib's `resolve` keeps an unscoped layer's
/// `Arc`, but only the jj-lib and jj-cli default layers (`StackedConfig::with_defaults`,
/// `CLI_DEFAULTS`) are shared between loads and compare by pointer; Zanshin's builtin layer, the
/// env base/override layers and the per-file layers are rebuilt per load and compare by text.
pub(crate) fn same_resolution(a: &StackedConfig, b: &StackedConfig) -> bool {
    a.layers().len() == b.layers().len()
        && a.layers().iter().zip(b.layers()).all(|(x, y)| {
            Arc::ptr_eq(x, y) || (x.source == y.source && x.path == y.path && x.data.to_string() == y.data.to_string())
        })
}

/// The migrations a resolved stack went through: each rewritten layer's source and the
/// migration's description, in layer order — `jj_lib::config::migrate`'s result.
pub(crate) type Deprecations = Vec<(ConfigSource, String)>;

/// Applies the CLI's `default_config_migrations()` to `config` (`cli/src/config.rs:980-1074` @
/// v0.47.1, applied by `CliRunner::run_internal` after every resolution, `cli_util.rs:4646-4740`):
/// today two rules, `fix.tools.<name>.line-range-arg` → `line-range-args` (the CLI
/// drops it in jj 0.51) and `git.sign-on-push` → `revsets.git-sign-on-push` (dropped in jj 0.52)
/// — re-check at every pin bump.
///
/// # Errors
///
/// - [`ConfigError::Load`] — a layer could not be rewritten, a `line-range-arg` is not a string
///   or a `git.sign-on-push` is not a boolean: the CLI's config error "Migration failed" with its
///   cause, and its hint naming the file it is in.
fn migrate(config: &mut StackedConfig) -> Result<Deprecations, ConfigError> {
    jj_lib::config::migrate(config, &[line_range_arg_rule(), sign_on_push_rule()]).map_err(|e| ConfigError::Load {
        reason: error_text(&e),
        hints: check_file_hint(e.source_path.as_deref()),
        fault: None,
    })
}

/// The CLI's rule for the deprecated `fix.tools.<name>.line-range-arg` (`cli/src/config.rs:974-1050`
/// @ v0.46.0), verbatim: each tool's old string becomes a one-element `line-range-args` array,
/// unless that key is already there (then the old one is just deleted).
fn line_range_arg_rule() -> ConfigMigrationRule {
    ConfigMigrationRule::custom(
        |layer| {
            let Ok(Some(tools_table)) = layer.look_up_table("fix.tools") else {
                return false;
            };
            tools_table.iter().any(|(_, item)| {
                item.as_table_like()
                    .is_some_and(|tool_config| tool_config.contains_key("line-range-arg"))
            })
        },
        line_range_arg_apply,
    )
}

/// The CLI's rule for the deprecated boolean `git.sign-on-push` (`cli/src/config.rs:1059-1072` @
/// v0.47.1), verbatim: `true` becomes `revsets.git-sign-on-push = "~signed() & mine()"`, `false`
/// becomes `"none()"`.
fn sign_on_push_rule() -> ConfigMigrationRule {
    ConfigMigrationRule::rename_update_value("git.sign-on-push", "revsets.git-sign-on-push", |old_value| {
        let value = old_value.as_bool().ok_or("expected a boolean")?;
        Ok(if value { "~signed() & mine()" } else { "none()" }.into())
    })
}

/// The apply half of [`line_range_arg_rule`], a named fn so a test can run it on a layer `matches`
/// would skip (jj-lib keeps `ConfigMigrationRule::apply` private).
fn line_range_arg_apply(layer: &mut ConfigLayer) -> Result<String, ConfigMigrateLayerError> {
    let bad_tool_names: Vec<String> = if let Ok(Some(tools_table)) = layer.look_up_table("fix.tools") {
        tools_table
            .iter()
            .filter(|(_, item)| {
                item.as_table_like()
                    .is_some_and(|tool_config| tool_config.contains_key("line-range-arg"))
            })
            .map(|(tool_name, _)| tool_name.to_owned())
            .collect()
    } else {
        Vec::new()
    };
    // WHY: unreachable after `matches`, kept as the CLI keeps it.
    if bad_tool_names.is_empty() {
        return Ok("`fix.tools.<name>.line-range-arg` is deprecated; use `line-range-args` instead.".into());
    }
    let mut messages = Vec::new();
    for tool_name in bad_tool_names {
        let old_name = &ConfigNamePathBuf::from_iter(["fix", "tools", &tool_name, "line-range-arg"]);
        let new_name = &ConfigNamePathBuf::from_iter(["fix", "tools", &tool_name, "line-range-args"]);
        let Ok(Some(old_value)) = layer.delete_value(old_name) else {
            continue;
        };
        if matches!(layer.look_up_item(new_name), Ok(Some(_))) {
            messages.push(format!("remove {old_name} (ignored because {new_name} is set)"));
            continue;
        }
        let Some(old_value_str) = old_value.as_str() else {
            return Err(ConfigMigrateLayerError::Type {
                name: old_name.to_string(),
                error: format!("Failed to migrate {old_name}, which was expected to be a string").into(),
            });
        };
        layer.set_value(new_name, ConfigValue::from_iter([old_value_str]))?;
        messages.push(format!(
            "replace {old_name} with {new_name} = [{}]",
            old_value.decorated("", "")
        ));
    }
    Ok(messages.join(", "))
}

/// The CLI's "Deprecated <source> config: <description>" warnings for `deprecations`
/// (`cli_util.rs:4726-4741` @ v0.46.0), one [`crate::WarningKind::ConfigDeprecated`] each.
pub(crate) fn deprecation_warnings(deprecations: Deprecations) -> Vec<crate::Warning> {
    deprecations
        .into_iter()
        .map(|(source, description)| {
            let source = match source {
                ConfigSource::Default => "default-provided",
                ConfigSource::System => "system-level",
                ConfigSource::EnvBase | ConfigSource::EnvOverrides => "environment-provided",
                ConfigSource::User => "user-level",
                ConfigSource::Repo => "repo-level",
                ConfigSource::Workspace => "workspace-level",
                ConfigSource::CommandArg => "CLI-provided",
            };
            crate::warning::local(
                crate::WarningKind::ConfigDeprecated,
                format!("Deprecated {source} config: {description}"),
            )
        })
        .collect()
}

/// Loads `repo`'s effective jj config stack, resolved for the CLI command its current call plays
/// ([`crate::Repo`]'s call start records it, Story 9.41). Re-read on every call — never cached.
///
/// While the call runs with the start-up `trunk()` fallback (Story 9.56, see
/// [`crate::Repo`]'s precondition), the stack carries one more, topmost layer setting
/// `revset-aliases."trunk()"` to `root()` — the CLI's `revset_aliases_map.insert("trunk()",
/// "root()")` (`cli/src/cli_util.rs:558-561` @ v0.46.0), so every revset, immutable set and
/// template the call parses sees it.
///
/// # Errors
///
/// - [`ConfigError::Load`] — a config file is unreadable or not valid TOML, a `config-id`
///   is malformed, or a `--when`/`[[--scope]]` condition has the wrong type.
pub(crate) fn load(repo: &Repo) -> Result<StackedConfig, ConfigError> {
    load_migrated(repo).map(|(config, _)| config)
}

/// [`load`] with the descriptions of the config migrations the stack went through — the start of
/// a call records them as warnings (Story 9.9).
///
/// # Errors
///
/// As [`load`].
pub(crate) fn load_migrated(repo: &Repo) -> Result<(StackedConfig, Deprecations), ConfigError> {
    load_migrated_for(repo, repo.command())
}

/// [`load`] resolved for `command` — for a `&self` read outside a call, which names the CLI
/// command whose output it replaces (Story 9.41).
///
/// # Errors
///
/// As [`load`].
pub(crate) fn load_for(repo: &Repo, command: CliCommand) -> Result<StackedConfig, ConfigError> {
    load_migrated_for(repo, command).map(|(config, _)| config)
}

fn load_migrated_for(repo: &Repo, command: CliCommand) -> Result<(StackedConfig, Deprecations), ConfigError> {
    let workspace = repo.workspace();
    let paths = WorkspacePaths {
        repo_path: workspace.repo_path(),
        workspace_root: workspace.workspace_root(),
    };
    let (mut config, deprecations) = load_with_migrated(&ConfigEnv::from_env(), Some(paths), command)?;
    if repo.trunk_fallback() {
        config.add_layer(trunk_fallback_layer());
    }
    Ok((config, deprecations))
}

/// The topmost layer of a call with the `trunk()` fallback: `trunk()` = `root()`.
fn trunk_fallback_layer() -> ConfigLayer {
    let mut layer = ConfigLayer::empty(ConfigSource::CommandArg);
    // WHY no error path: the name is a literal two-segment key and the value a plain string.
    let _ = layer.set_value(["revset-aliases", "trunk()"], "root()");
    layer
}

/// Whether a non-default layer of `config` defines `revset-aliases."trunk()"` — the only way the
/// alias can fail to resolve: the builtin one is a `latest(… | root())` of `remote_bookmarks()`,
/// which always resolves. Lets the precondition skip the `trunk()` check's head load otherwise.
pub(crate) fn trunk_alias_redefined(config: &StackedConfig) -> bool {
    config
        .layers()
        .iter()
        .filter(|layer| layer.source != ConfigSource::Default)
        .any(|layer| {
            layer
                .look_up_table("revset-aliases")
                .ok()
                .flatten()
                .is_some_and(|table| table.contains_key("trunk()"))
        })
}

/// Turns a resolved stack into the `UserSettings` jj-lib signs commits and operations with.
///
/// `UserSettings::from_config_and_home_dir` reads `user.*`, `operation.*`, `debug.*` and
/// `signing.*` eagerly, so a wrong-typed value there refuses HERE — naming the key — exactly
/// where the CLI fails at start-up. `env`'s canonicalized `$HOME` is what jj-lib expands a
/// `~/` config path against — the CLI passes its `ConfigEnv::home_dir()`
/// (`cli/src/cli_util.rs:4747-4750` @ v0.46.0).
pub(crate) fn settings_from(env: &ConfigEnv, config: StackedConfig) -> Result<UserSettings, ConfigError> {
    UserSettings::from_config_and_home_dir(config, env.home_dir.clone()).map_err(|e| value_error(&e))
}

/// The `UserSettings` an EXISTING workspace is opened with: its full effective stack, resolved
/// for `command` (Story 9.41).
///
/// Takes the loader, not a `Workspace`, because the settings must exist BEFORE the workspace
/// is loaded — this is `Workspace::load`'s own body split in two (`workspace.rs:410-419`), and
/// `loader.repo_path()` has already followed a secondary workspace's `.jj/repo` FILE.
///
/// # Errors
///
/// - [`ConfigError::Load`] — a stack file is unreadable or not valid TOML, a `config-id` is
///   malformed, or a value has the wrong type; the key, or the file (in the reason or its hint),
///   is named.
pub(crate) fn user_settings_for(
    loader: &dyn WorkspaceLoader,
    command: CliCommand,
) -> Result<UserSettings, ConfigError> {
    let paths = WorkspacePaths {
        repo_path: loader.repo_path(),
        workspace_root: loader.workspace_root(),
    };
    let env = ConfigEnv::from_env();
    settings_from(&env, load_with(&env, Some(paths), command)?)
}

/// The CLI's start-up config check, run FIRST by every creation path (`init`, `clone`,
/// conversions): before any command touches a path, the CLI loads and resolves the stack
/// outside a workspace and builds `UserSettings` from it (`CliRunner::run_internal`,
/// `cli/src/cli_util.rs:4663-4750` @ v0.46.0). A broken system/user file or a wrong-typed
/// `user.*` / `operation.*` value therefore refuses before a destination is created and wins
/// over every path or precondition error — only a fault that needs the new workspace's paths
/// (a scoped table) surfaces later, in [`user_settings_for_new_workspace`]. Returns the checked
/// stack: `jj git init` / `jj git clone` read `git.colocate` and `git.object-hash` from it
/// (Story 9.20), as the CLI reads them from its start-up `command.settings()`.
///
/// The stack's migrations are recorded into `sink` as the CLI prints them — "Deprecated …
/// config" warnings ([`deprecation_warnings`]), after its last resolution and before it builds
/// `UserSettings` (`cli_util.rs:4646-4750` @ v0.46.0) — so a wrong-typed value that refuses
/// below still leaves them on the error. The creation's later loads
/// ([`user_settings_for_new_workspace`], the conversions' snapshot) stay silent: the CLI prints
/// them once per command.
///
/// `command` is the creation's CLI command (`"git init"`, `"git clone"`; Story 9.41): its
/// `--when.commands` scopes apply to the start-up stack, as the CLI names the command before
/// this resolution (`cli_util.rs:4701`).
///
/// # Errors
///
/// - [`ConfigError::Load`] — as [`user_settings_for`].
pub(crate) fn check_startup_stack(
    command: CliCommand,
    sink: &mut crate::warning::Warnings,
) -> Result<StackedConfig, ConfigError> {
    let env = ConfigEnv::from_env();
    let (config, deprecations) = load_with_migrated(&env, None, command)?;
    sink.extend(deprecation_warnings(deprecations));
    settings_from(&env, config.clone())?;
    Ok(config)
}

/// The `UserSettings` the workspace at `workspace_root` is CREATED with (`init`, `clone`,
/// conversions) — the CLI's `settings_for_new_workspace` (`cli/src/cli_util.rs:373-389` @
/// v0.46.0): the stack is built for the NEW workspace's paths (`<root>/.jj/repo`, `<root>`),
/// so `--when.repositories` / `--when.workspaces` scopes (a per-directory identity) already
/// apply to what the creation writes. Normally no repo or workspace config file exists there
/// yet; whatever is there is read, exactly as the CLI's reload reads it.
///
/// Runs once the creation's root is known — after [`check_startup_stack`], as the CLI runs it
/// after its start-up. Resolved for the creation's `command`, as the CLI's
/// `settings_for_new_workspace` clones its start-up `ConfigEnv`, command name included
/// (`cli_util.rs:378-394` @ v0.46.0; Story 9.41).
///
/// # Errors
///
/// - [`ConfigError::Load`] — as [`user_settings_for`].
pub(crate) fn user_settings_for_new_workspace(
    workspace_root: &Path,
    command: CliCommand,
) -> Result<UserSettings, ConfigError> {
    let paths = WorkspacePaths {
        repo_path: &workspace_root.join(".jj").join("repo"),
        workspace_root,
    };
    let env = ConfigEnv::from_env();
    settings_from(&env, load_with(&env, Some(paths), command)?)
}

/// The `ConfigGetError` down `err`'s `source()` chain.
///
/// jj-lib reads several keys itself from the settings a workspace is loaded or created with —
/// the working copy's `ui.conflict-marker-style`, `working-copy.*` and `fsmonitor.*`
/// (`TreeStateSettings::try_from_user_settings`) among them — and keeps a wrong-typed value's
/// `ConfigGetError` as a `#[source]` behind its own error.
fn source_config_get_error<'e>(err: &'e (dyn std::error::Error + 'static)) -> Option<&'e ConfigGetError> {
    std::iter::successors(Some(err), |&e| e.source()).find_map(|e| e.downcast_ref())
}

/// A workspace load/creation fault: no hint, as the CLI reports its own failure there.
fn workspace_fault(reason: String, err: &ConfigGetError) -> ConfigError {
    ConfigError::Load {
        reason,
        hints: Vec::new(),
        fault: config_fault::of_type(err),
    }
}

/// The config fault behind a failed workspace LOAD, if that is what it was.
///
/// A wrong-typed value in any layer of the stack fails the load exactly where the CLI fails
/// too, because jj-lib reads it from the settings the workspace is loaded WITH. Most readers
/// keep the `ConfigGetError` in the source chain ([`has_config_get_error`]); the git backend's
/// factory (`UserSettings::git_backend_settings`: `git.executable-path` and its siblings) wraps
/// it TRANSPARENTLY (`StoreLoadError::Backend` → `BackendLoadError(ConfigGetError)`,
/// `default_backend_factories.rs` @ jj-lib 0.47.0), which hides it from the chain, so that one is
/// checked by type. The reason is the CLI's load-failure text without its label
/// (`map_workspace_load_error`, `cli/src/cli_util.rs:3026-3060` @ v0.47.0); no hint.
pub(crate) fn load_config_fault(err: &WorkspaceLoadError) -> Option<ConfigError> {
    let git = match err {
        WorkspaceLoadError::StoreLoadError(StoreLoadError::Backend(BackendLoadError(inner))) => inner.downcast_ref(),
        _ => None,
    };
    let source = git.or_else(|| source_config_get_error(err))?;
    let reason = match err {
        WorkspaceLoadError::StoreLoadError(e @ (StoreLoadError::ReadError { .. } | StoreLoadError::Backend(_))) => {
            message_text("The repository appears broken or inaccessible", e)
        }
        // `Signing`: the CLI's `user_error`.
        WorkspaceLoadError::StoreLoadError(e) => error_text(e),
        // `WorkingCopyState` is transparent: its Display and sources are the inner error's.
        _ => error_text(err),
    };
    Some(workspace_fault(reason, source))
}

/// The config fault behind a failed workspace CREATION, if that is what it was — the
/// creation-side twin of [`load_config_fault`]: every `Workspace::init_*_git` reads the same
/// `git.*` keys, transparently wrapped as `BackendInitError(ConfigGetError)`. The reason is the
/// CLI's creation-failure text without its label (`From<WorkspaceInitError>`,
/// `cli/src/command_error.rs:501-530` @ v0.47.0); no hint.
pub(crate) fn init_config_fault(err: &WorkspaceInitError) -> Option<ConfigError> {
    let git = match err {
        WorkspaceInitError::Backend(BackendInitError(inner)) => inner.downcast_ref(),
        _ => None,
    };
    let source = git.or_else(|| source_config_get_error(err))?;
    let reason = match err {
        // Both variants are transparent: Display and sources are the inner error's.
        WorkspaceInitError::Backend(_) | WorkspaceInitError::WorkingCopyState(_) => {
            message_text("Failed to access the repository", err)
        }
        _ => error_text(err),
    };
    Some(workspace_fault(reason, source))
}

/// The effective `user.email` of a loaded stack — the `mine()` revset's input.
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a string.
pub(crate) fn user_email(config: &StackedConfig) -> Result<String, ConfigError> {
    config.get("user.email").map_err(|e| value_error(&e))
}

/// The effective `debug.commit-timestamp` (`JJ_TIMESTAMP`) of a loaded stack, read as jj-lib's
/// `UserSettings` reads it (`to_timestamp`, `lib/src/settings.rs:142-154` @ v0.47.1): a string or
/// a TOML date-time, in RFC 3339. `None` when no layer sets it.
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a date-time, or out of range.
pub(crate) fn commit_timestamp(config: &StackedConfig) -> Result<Option<jiff::Timestamp>, ConfigError> {
    config
        .get_value_with("debug.commit-timestamp", |value| {
            let text = match (value.as_str(), value.as_datetime()) {
                (Some(text), _) => text.to_owned(),
                (None, Some(datetime)) => datetime.to_string(),
                (None, None) => return Err(format!("invalid type: {}, expected a date-time", value.type_name()).into()),
            };
            let stamp = jj_lib::time_util::parse_from_rfc3339(&text)?;
            jiff::Timestamp::from_millisecond(stamp.timestamp.0)
                .map_err(Box::<dyn std::error::Error + Send + Sync>::from)
        })
        .optional()
        .map_err(|e| value_error(&e))
}

// ── Stack fingerprint ─────────────────────────────────────────────────────────────

/// One file of the stack as the fingerprint sees it: its path, and — when it exists — its
/// modification time and length. Also the Git config stamp of [`crate::Repo`] (Story 9.45
/// follow-up).
#[derive(Debug, Clone, PartialEq, Eq)]
pub(crate) struct FileStamp {
    path: PathBuf,
    meta: Option<(Option<SystemTime>, u64)>,
}

pub(crate) fn stamp(path: &Path) -> FileStamp {
    FileStamp {
        path: path.to_owned(),
        meta: std::fs::metadata(path).ok().map(|m| (m.modified().ok(), m.len())),
    }
}

/// Stamps one system/user candidate: the path itself, plus — for a directory — every `*.toml`
/// entry `load_dir` would read. A directory's own mtime changes when an entry is added or
/// removed, but NOT when an entry is edited, so the entries are stamped individually.
fn stamp_candidate(path: &Path, out: &mut Vec<FileStamp>) {
    out.push(stamp(path));
    let mut entries: Vec<PathBuf> = std::fs::read_dir(path)
        .into_iter()
        .flatten()
        .flatten()
        .map(|entry| entry.path())
        .filter(|p| p.extension() == Some(OsStr::new("toml")))
        .collect();
    entries.sort_unstable();
    out.extend(entries.iter().map(|p| stamp(p)));
}

/// What the effective stack of one workspace was derived from.
///
/// Equal fingerprints mean the stack cannot have changed: every file it reads or could read
/// (existing or not) with its mtime and length, the id files that select the secure layers,
/// and the environment inputs — the whole environment (it feeds both env layers and
/// `--when.environments` scopes) plus the `whoami` values. Cheap: a handful of `stat`s.
#[derive(Debug, Clone, PartialEq, Eq)]
pub(crate) struct StackFingerprint {
    files: Vec<FileStamp>,
    environment: HashMap<String, String>,
    hostname: Option<String>,
    username: Option<String>,
}

/// [`stack_fingerprint`] over an explicit environment.
fn fingerprint_with(env: &ConfigEnv, paths: WorkspacePaths<'_>) -> Result<StackFingerprint, ConfigError> {
    let mut files = Vec::new();
    let system = system_config_paths(env.system_config_dir.as_deref(), env.jj_config.as_deref());
    for path in system.iter().chain(&env_user_config_paths(env)) {
        stamp_candidate(path, &mut files);
    }
    for layer in secure_layers(env, paths) {
        files.push(stamp(&layer.dir.join(layer.id_file_name)));
        let resolved = secure_config_path(
            &layer.dir,
            layer.id_file_name,
            layer.legacy_file_name,
            layer.root_config_dir.as_deref(),
        )?;
        files.extend(resolved.as_deref().map(stamp));
    }
    Ok(StackFingerprint {
        files,
        environment: env.environment.clone(),
        hostname: env.hostname.clone(),
        username: env.username.clone(),
    })
}

/// Fingerprints the effective stack of the workspace at `workspace_root` (whose repo lives at
/// `repo_path`) — [`crate::Repo`]'s trigger to re-derive its settings.
///
/// # Errors
///
/// - [`ConfigError::Load`] — a `config-id` is malformed or unreadable, the same fault the
///   stack itself would refuse with.
pub(crate) fn stack_fingerprint(repo_path: &Path, workspace_root: &Path) -> Result<StackFingerprint, ConfigError> {
    fingerprint_with(
        &ConfigEnv::from_env(),
        WorkspacePaths {
            repo_path,
            workspace_root,
        },
    )
}

/// Loads `workspace`'s effective jj config stack, for a caller that has no [`Repo`] yet.
///
/// [`load`] is the usual entry point; this exists because `Repo::clone` must read the
/// effective config of the workspace it just initialised, several steps BEFORE that workspace
/// is wrapped in a [`Repo`]. Resolved for the creation's `command` (Story 9.41).
///
/// # Errors
///
/// - [`ConfigError::Load`] — a config file is unreadable or not valid TOML, a `config-id`
///   is malformed, or a `--when`/`[[--scope]]` condition has the wrong type.
pub(crate) fn load_for_workspace(workspace: &Workspace, command: CliCommand) -> Result<StackedConfig, ConfigError> {
    // `repo_path()` is jj-lib's already-resolved `.jj/repo` — it follows the FILE
    // indirection a secondary workspace uses.
    let paths = WorkspacePaths {
        repo_path: workspace.repo_path(),
        workspace_root: workspace.workspace_root(),
    };
    load_with(&ConfigEnv::from_env(), Some(paths), command)
}

/// Reads the four effective `jj log` defaults out of a loaded stack.
///
/// Mirrors `cli/src/commands/log.rs:144/202` @ v0.46.0 (hard type errors) and
/// `cli/src/cli_util.rs:987-1009` (the `revsets.short-prefixes` → `revsets.log` fallback,
/// which triggers on ABSENCE only — an explicit `""` means disabled and is returned as-is).
///
/// # Errors
///
/// - [`ConfigError::Load`] — a value has the wrong type, or is missing from every layer
///   (impossible while the builtin layer is present).
pub(crate) fn log_defaults(config: &StackedConfig) -> Result<LogDefaults, ConfigError> {
    let log: String = config.get("revsets.log").map_err(|e| value_error(&e))?;
    let log_graph_prioritize: String = config
        .get("revsets.log-graph-prioritize")
        .map_err(|e| value_error(&e))?;
    let short_prefixes = config
        .get::<String>("revsets.short-prefixes")
        .optional()
        .map_err(|e| value_error(&e))?
        .unwrap_or_else(|| log.clone());
    let synthetic_elided: bool = config
        .get("ui.log-synthetic-elided-nodes")
        .map_err(|e| value_error(&e))?;
    Ok(LogDefaults {
        log,
        log_graph_prioritize,
        short_prefixes,
        synthetic_elided,
    })
}

/// Reads the effective `ui.conflict-marker-style` out of a loaded stack (Story 9.4).
///
/// Mirrors `cli/src/cli_util.rs:962`/`:1074`, where the CLI reads exactly this key to build
/// `ConflictMaterializeOptions.marker_style` for `jj file show`. The value comes from the
/// user's own config through [`load`], with [`BUILTIN_CONFIG_TOML`]'s `"diff"` — the CLI's
/// own default (`cli/src/config/misc.toml:45`) — as the lowest layer, so a Rust constant
/// never decides how a conflict is rendered.
///
/// Returns a `jj_lib` type, which is why it is `pub(crate)`: no `jj_lib` type may appear in
/// a public position (FR-JJ-16).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not one of jj's four style names, or is missing
///   from every layer (impossible while the builtin layer is present).
pub(crate) fn conflict_marker_style(
    config: &StackedConfig,
) -> Result<jj_lib::conflicts::ConflictMarkerStyle, ConfigError> {
    // WHY no hint: jj-lib reads this key at workspace load, where the CLI gives none.
    config
        .get("ui.conflict-marker-style")
        .map_err(|e| workspace_value_error(&e))
}

/// How the color-words diff shows a conflicted side (`diff.color-words.conflict`, Story 5.10) —
/// the CLI's `ConflictDiffMethod` (`cli/src/diff_util.rs:751-760` @ v0.47.0).
#[derive(Clone, Copy, Debug, PartialEq, Eq, serde::Deserialize)]
#[serde(rename_all = "kebab-case")]
pub(crate) enum ConflictDiffMethod {
    /// Diff the conflict's materialized marker text.
    Materialize,
    /// Diff each pair of left and right conflict terms.
    Pair,
}

/// The effective `diff.color-words.*` options (Story 5.10).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct ColorWordsOptions {
    /// `diff.color-words.context`.
    pub(crate) context: usize,
    /// `diff.color-words.max-inline-alternation`; `None` = unlimited (`-1`).
    pub(crate) max_inline_alternation: Option<usize>,
    /// `diff.color-words.conflict`.
    pub(crate) conflict: ConflictDiffMethod,
}

/// Reads the effective `diff.color-words.*` keys out of a loaded stack (Story 5.10).
///
/// Mirrors `ColorWordsDiffOptions::from_settings` (`cli/src/diff_util.rs:793-812` @ v0.47.0):
/// `max-inline-alternation` first (`-1` = unlimited, another negative value a type error), then
/// `conflict`, then `context`, so a malformed value fails the diff even when the caller passes its
/// own context, as `--context` overrides only after the read. The defaults (3, 3, `materialize`)
/// come from jj-cli's own default layers ([`CLI_DEFAULTS`]).
///
/// # Errors
///
/// - [`ConfigError::Load`] — a value has the wrong type or is out of range, or is missing from
///   every layer (impossible while the jj-cli default layers are present).
pub(crate) fn diff_color_words(config: &StackedConfig) -> Result<ColorWordsOptions, ConfigError> {
    let name = "diff.color-words.max-inline-alternation";
    let max_inline_alternation = match config.get::<i64>(name).map_err(|e| value_error(&e))? {
        -1 => None,
        n => Some(usize::try_from(n).map_err(|err| {
            value_error(&ConfigGetError::Type {
                name: name.to_owned(),
                error: err.into(),
                source_path: None,
            })
        })?),
    };
    Ok(ColorWordsOptions {
        conflict: config.get("diff.color-words.conflict").map_err(|e| value_error(&e))?,
        context: config.get("diff.color-words.context").map_err(|e| value_error(&e))?,
        max_inline_alternation,
    })
}

/// Reads the effective `git import` options out of a loaded stack (Story 9.5).
///
/// Mirrors `cli/src/git_util.rs::load_git_import_options` @ v0.46.0 for the two keys it
/// reads off config: `git.abandon-unreachable-commits` and
/// `git.record-synthetic-predecessors`. Both already resolve through
/// `StackedConfig::with_defaults()` — they are jj-lib's own `config/misc.toml` defaults
/// (`true`/`true`) — so no [`BUILTIN_CONFIG_TOML`] entry is added and no Rust constant
/// decides for a user who set `abandon-unreachable-commits = false` (FR-JJ-17).
///
/// The CLI builds those two from `jj_lib::git::GitSettings::from_settings` (jj-lib
/// `git.rs:107-115` @ 0.44.0), which also type-checks `git.executable-path` (a path) and
/// `git.write-change-id-header` (a boolean); both are read here too, their values discarded,
/// so a wrong-typed one fails every import site exactly as it fails the CLI's. Both have
/// jj-lib `config/misc.toml` defaults, so an unset key reads fine.
///
/// `remote_auto_track_bookmarks` is the CLI's `parse_remote_auto_track_bookmarks_map`
/// (`cli/src/revset_util.rs:382-397,463-488` @ v0.47.0): one string-expression matcher per
/// `remotes.<name>.auto-track-bookmarks` (Story 9.26), so every import site — fetch, import,
/// clone, convert and the pre-verb snapshot — auto-tracks exactly what the user's CLI does.
///
/// Returns a `jj_lib` type, which is why it is `pub(crate)` (FR-JJ-16).
///
/// # Errors
///
/// - [`ConfigError::Load`] — any of the four `git.*` keys above is present with a value of the
///   wrong type, or is missing from every layer (impossible while jj-lib's own defaults layer
///   is present); a `remotes.<name>` entry is not a table of the known string keys; or an
///   `auto-track-bookmarks` value does not parse (the CLI's
///   ``Invalid `remotes.<name>.auto-track-bookmarks`: …``).
pub(crate) fn git_import_options(config: &StackedConfig) -> Result<jj_lib::git::GitImportOptions, ConfigError> {
    // WHY read and discard: `GitSettings::from_settings` (jj-lib `git.rs:107-115` @ 0.44.0)
    // reads all four `git.*` keys before the CLI builds its import options, so a wrong-typed
    // `executable-path` / `write-change-id-header` fails the CLI's import too.
    let _executable_path: std::path::PathBuf = config.get("git.executable-path").map_err(|e| value_error(&e))?;
    let _write_change_id_header: bool = config.get("git.write-change-id-header").map_err(|e| value_error(&e))?;
    Ok(jj_lib::git::GitImportOptions {
        abandon_unreachable_commits: config
            .get("git.abandon-unreachable-commits")
            .map_err(|e| value_error(&e))?,
        record_synthetic_predecessors: config
            .get("git.record-synthetic-predecessors")
            .map_err(|e| value_error(&e))?,
        remote_auto_track_bookmarks: remote_auto_track_bookmarks(config)?,
    })
}

/// The CLI's `parse_remote_auto_track_bookmarks_map` over the effective `[remotes]` table —
/// jj-lib's `RemoteSettings::table_from_settings` read off the stack directly, then each
/// `auto-track-bookmarks` parsed as a string expression and turned into its matcher.
fn remote_auto_track_bookmarks(
    config: &StackedConfig,
) -> Result<HashMap<jj_lib::ref_name::RemoteNameBuf, jj_lib::str_util::StringMatcher>, ConfigError> {
    let mut matchers = HashMap::new();
    for (remote, settings) in every_remote_settings(config)? {
        let Some(text) = settings.auto_track_bookmarks else {
            continue;
        };
        let expression = parse_remote_string_expression(config, &remote, &text, "auto-track-bookmarks")?;
        matchers.insert(remote, expression.to_matcher());
    }
    Ok(matchers)
}

/// The CLI's `parse_remote_auto_track_bookmarks_map_for_new_bookmarks`
/// (`cli/src/revset_util.rs:399-435` @ v0.47.0), the matchers `jj bookmark create` auto-tracks
/// with: per remote, the UNION of `remotes.<name>.auto-track-bookmarks` and
/// `remotes.<name>.auto-track-created-bookmarks` (either alone suffices; a remote with neither
/// has no entry).
///
/// Name-ordered: the CLI's `HashMap` iterates in an unspecified order, so name order is the one
/// deterministic choice for the warnings the caller emits per remote. Returns `jj_lib` types,
/// which is why it is `pub(crate)` (FR-JJ-16).
///
/// # Errors
///
/// - [`ConfigError::Load`] — a `remotes.<name>` entry is not a table of the known string keys,
///   or either value does not parse (the CLI's ``Invalid `remotes.<name>.<field>`: …``). Every
///   remote is parsed, whether or not a caller's name would match it.
pub(crate) fn remote_auto_track_bookmarks_for_new_bookmarks(
    config: &StackedConfig,
) -> Result<BTreeMap<jj_lib::ref_name::RemoteNameBuf, jj_lib::str_util::StringMatcher>, ConfigError> {
    let mut matchers = BTreeMap::new();
    for (remote, settings) in every_remote_settings(config)? {
        let mut expressions = Vec::new();
        if let Some(text) = &settings.auto_track_bookmarks {
            expressions.push(parse_remote_string_expression(
                config,
                &remote,
                text,
                "auto-track-bookmarks",
            )?);
        }
        if let Some(text) = &settings.auto_track_created_bookmarks {
            expressions.push(parse_remote_string_expression(
                config,
                &remote,
                text,
                "auto-track-created-bookmarks",
            )?);
        }
        if expressions.is_empty() {
            continue;
        }
        matchers.insert(
            remote,
            jj_lib::str_util::StringExpression::union_all(expressions).to_matcher(),
        );
    }
    Ok(matchers)
}

/// jj-lib's `RemoteSettings::table_from_settings` read off the stack directly, in the stack's
/// key order: one `(remote, settings)` per `remotes.<name>` entry. `pub(crate)` since Story 9.30,
/// whose fetch reads every entry right after its transaction starts, as the CLI's
/// `remote_settings()` does.
pub(crate) fn every_remote_settings(
    config: &StackedConfig,
) -> Result<Vec<(jj_lib::ref_name::RemoteNameBuf, jj_lib::settings::RemoteSettings)>, ConfigError> {
    let names: Vec<String> = config.table_keys("remotes").map(str::to_owned).collect();
    names
        .into_iter()
        .map(|name| {
            let settings: jj_lib::settings::RemoteSettings =
                config.get(["remotes", name.as_str()]).map_err(|e| value_error(&e))?;
            Ok((name.as_str().into(), settings))
        })
        .collect()
}

/// The CLI's `parse_remote_string_expression` (`cli/src/revset_util.rs:463-488` @ v0.47.0):
/// one `remotes.<remote>.<field>` value parsed as a string expression, refusing as the CLI's
/// `config_error_with_message` prints it — ``Invalid `remotes.<remote>.<field>`: <kind>`` plus
/// the parse error's own `Caused by:` lines, its pest caret diagram included — with
/// `revset_parse_error_hint`'s line as the hint. Its diagnostics sink is dropped — jj-lib emits
/// none for string patterns (as `bookmark_ops::union_expression` documents). `text` was read from
/// `config`, which also says what file the error's fault names. `pub(crate)` for clone's fetch
/// presets, which the CLI parses with the same function.
pub(crate) fn parse_remote_string_expression(
    config: &StackedConfig,
    remote: &jj_lib::ref_name::RemoteName,
    text: &str,
    field: &str,
) -> Result<jj_lib::str_util::StringExpression, ConfigError> {
    jj_lib::revset::parse_string_expression(&mut jj_lib::revset::RevsetDiagnostics::new(), text).map_err(|e| {
        let mut lines = vec![format!(
            "Invalid `remotes.{}.{field}`: {}",
            remote.as_symbol(),
            e.kind()
        )];
        lines.extend(crate::warning::caused_by(Some(&e)));
        ConfigError::Load {
            reason: lines.join("\n"),
            hints: crate::revset::parse_hint(&e).into_iter().collect(),
            fault: config_fault::setting(config, ["remotes", remote.as_str(), field]).user_fault(),
        }
    })
}

/// Reads the effective `snapshot.auto-update-stale` (Story 9.26) — the CLI's
/// `settings().get_bool("snapshot.auto-update-stale")` (`cli/src/cli_util.rs:500` @ v0.46.0),
/// whose default `false` is [`BUILTIN_CONFIG_TOML`]'s (the CLI's `config/misc.toml`).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a boolean (the key is named), or is missing from
///   every layer (impossible while the builtin layer is present).
pub(crate) fn snapshot_auto_update_stale(config: &StackedConfig) -> Result<bool, ConfigError> {
    config.get("snapshot.auto-update-stale").map_err(|e| value_error(&e))
}

/// Reads the effective `git.colocate` (Story 9.23) — the CLI's `settings().get_bool("git.colocate")`
/// in `jj workspace add` (`cli/src/commands/workspace/add.rs:150-151` @ v0.46.0), read only when
/// the current workspace is colocated and neither `--colocate` nor `--no-colocate` was given.
/// Its default `true` is [`BUILTIN_CONFIG_TOML`]'s (the CLI's `config/misc.toml:27-28`).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a boolean (the key is named), or is missing from
///   every layer (impossible while the builtin layer is present).
pub(crate) fn git_colocate(config: &StackedConfig) -> Result<bool, ConfigError> {
    config.get("git.colocate").map_err(|e| value_error(&e))
}

/// Reads the effective `git.object-hash` (Story 9.20) — the CLI's
/// `settings().get::<ObjectHash>("git.object-hash")` in `jj git init` / `jj git clone`
/// (`cli/src/commands/git/init.rs:172-175`, `clone.rs:212-215` @ v0.46.0), read only when no
/// `--object-hash` was given. Its default `"sha1"` is [`BUILTIN_CONFIG_TOML`]'s (the CLI's
/// `config/misc.toml:29`).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is neither `"sha1"` nor `"sha256"` (the key is named), or
///   is missing from every layer (impossible while the builtin layer is present).
pub(crate) fn git_object_hash(config: &StackedConfig) -> Result<crate::ObjectHash, ConfigError> {
    config
        .get_value_with("git.object-hash", |value| match value.as_str() {
            Some("sha1") => Ok(crate::ObjectHash::Sha1),
            Some("sha256") => Ok(crate::ObjectHash::Sha256),
            _ => Err(format!("unknown variant {value}, expected `sha1` or `sha256`")),
        })
        .map_err(|e| value_error(&e))
}

/// Reads the effective `git.track-default-bookmark-on-clone` (Story 9.20) — the CLI's
/// `settings.get_bool(..)` in `jj git clone`'s fetch (`cli/src/commands/git/clone.rs:390` @
/// v0.46.0). Its default `true` is [`BUILTIN_CONFIG_TOML`]'s (the CLI's `config/misc.toml:32`).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a boolean (the key is named).
pub(crate) fn git_track_default_bookmark_on_clone(config: &StackedConfig) -> Result<bool, ConfigError> {
    config
        .get("git.track-default-bookmark-on-clone")
        .map_err(|e| value_error(&e))
}

/// Reads the effective `revsets.git-sign-on-push` revset TEXT — the commits a push signs, the
/// CLI's `get_string` in `jj git push`'s `sign_commits_before_push` (`push.rs:956-959` @ v0.47.1).
/// Its default `"none()"` is [`BUILTIN_CONFIG_TOML`]'s (the CLI's `config/revsets.toml:9`); a
/// deprecated `git.sign-on-push` reaches it through [`migrate`].
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a string (the key is named).
pub(crate) fn git_sign_on_push(config: &StackedConfig) -> Result<String, ConfigError> {
    config.get("revsets.git-sign-on-push").map_err(|e| value_error(&e))
}

/// Reads the effective `git.private-commits` revset TEXT (Story 9.20) — the CLI's `get_string` in
/// `jj git push`'s commit checks (`push.rs:808` @ v0.46.0). Its default `"none()"` is
/// [`BUILTIN_CONFIG_TOML`]'s (the CLI's `config/misc.toml:30`).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a string (the key is named).
pub(crate) fn git_private_commits(config: &StackedConfig) -> Result<String, ConfigError> {
    config.get("git.private-commits").map_err(|e| value_error(&e))
}

/// Reads the effective `revsets.git-push` revset TEXT (Story 9.20) — the CLI's `get_string` in
/// `jj git push` without explicit targets (`push.rs:420-422` @ v0.46.0). Its default
/// `remote_bookmarks(remote=exact:remote)..@` is [`BUILTIN_CONFIG_TOML`]'s (the CLI's
/// `config/revsets.toml:8`).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a string (the key is named).
pub(crate) fn revsets_git_push(config: &StackedConfig) -> Result<String, ConfigError> {
    config.get("revsets.git-push").map_err(|e| value_error(&e))
}

/// Reads the effective `revsets.bookmark-advance-to` revset TEXT (Story 9.19) — the CLI's
/// `get_string` in `jj bookmark advance` without `--to` (`bookmark/advance.rs:79-85` @ v0.46.0).
/// Its default `"@"` is jj-cli's own ([`CLI_DEFAULTS`], the CLI's `config/revsets.toml:20`).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a string (the key is named).
pub(crate) fn revsets_bookmark_advance_to(config: &StackedConfig) -> Result<String, ConfigError> {
    config.get("revsets.bookmark-advance-to").map_err(|e| value_error(&e))
}

/// Reads the effective `revsets.workspace-add` revset TEXT — the CLI's `get_string` in
/// `jj workspace add` without `--revision` (`workspace/add.rs:154-156` @ v0.48.0). Its default
/// `"heads(::@ & immutable())"` is jj-cli's own ([`CLI_DEFAULTS`]).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a string (the key is named).
pub(crate) fn revsets_workspace_add(config: &StackedConfig) -> Result<String, ConfigError> {
    config.get("revsets.workspace-add").map_err(|e| value_error(&e))
}

/// Reads the effective `revsets.bookmark-advance-from` revset TEXT (Story 9.19) — the CLI's
/// `get_string` in `jj bookmark advance` without names (`bookmark/advance.rs:114-116` @ v0.46.0).
/// Its default `"heads(::to & bookmarks())"` is jj-cli's own ([`CLI_DEFAULTS`], the CLI's
/// `config/revsets.toml:21`).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a string (the key is named).
pub(crate) fn revsets_bookmark_advance_from(config: &StackedConfig) -> Result<String, ConfigError> {
    config.get("revsets.bookmark-advance-from").map_err(|e| value_error(&e))
}

/// Reads the effective `ui.bookmark-list-sort-keys` (Story 9.19) — the CLI's `get_value_with(…,
/// commit_ref_list::parse_sort_keys)` in `jj bookmark list` without `--sort`
/// (`bookmark/list.rs:186-190`, `commit_ref_list.rs:169-182` @ v0.46.0): an array of the CLI's
/// key spellings (`name`, `name-`, `author-date-`, …). Its default `["name"]` is jj-cli's own
/// ([`CLI_DEFAULTS`], the CLI's `config/misc.toml:48`).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not an array ("Expected an array of sort keys as
///   strings"), an item is not a string ("Expected sort key as a string") or not a key clap
///   knows ("invalid variant: …"); the key is named.
pub(crate) fn ui_bookmark_list_sort_keys(
    config: &StackedConfig,
) -> Result<Vec<crate::bookmarks::BookmarkSortKey>, ConfigError> {
    config
        .get_value_with("ui.bookmark-list-sort-keys", |value| parse_sort_keys(&value))
        .map_err(|e| value_error(&e))
}

/// Reads the effective `ui.tag-list-sort-keys` (Story 9.59) — the CLI's `get_value_with(…,
/// commit_ref_list::parse_sort_keys)` in `jj tag list` without `--sort` (`tag/list.rs:173-177` @
/// v0.47.0). Its default `["name"]` is jj-cli's own ([`CLI_DEFAULTS`], the CLI's
/// `config/misc.toml:49`).
///
/// # Errors
///
/// As [`ui_bookmark_list_sort_keys`]'s, naming `ui.tag-list-sort-keys`.
pub(crate) fn ui_tag_list_sort_keys(
    config: &StackedConfig,
) -> Result<Vec<crate::bookmarks::BookmarkSortKey>, ConfigError> {
    config
        .get_value_with("ui.tag-list-sort-keys", |value| parse_sort_keys(&value))
        .map_err(|e| value_error(&e))
}

/// The CLI's `parse_sort_keys` (`commit_ref_list.rs:169-182` @ v0.46.0), its messages verbatim
/// (the last one is clap's `ValueEnum::from_str`).
fn parse_sort_keys(value: &ConfigValue) -> Result<Vec<crate::bookmarks::BookmarkSortKey>, String> {
    let Some(array) = value.as_array() else {
        return Err("Expected an array of sort keys as strings".to_owned());
    };
    array
        .iter()
        .map(|item| {
            let key = item
                .as_str()
                .ok_or_else(|| "Expected sort key as a string".to_owned())?;
            crate::bookmarks::BookmarkSortKey::from_cli_name(key).ok_or_else(|| format!("invalid variant: {key}"))
        })
        .collect()
}

/// Reads the effective `templates.git_push_bookmark` TEXT (Story 9.20) — the CLI's `get_string`
/// in `jj git push --change` (`push.rs:1323` @ v0.46.0). Its default is jj-cli's own
/// ([`CLI_DEFAULTS`], the CLI's `config/templates.toml:30`).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a string (the key is named).
pub(crate) fn templates_git_push_bookmark(config: &StackedConfig) -> Result<String, ConfigError> {
    config.get("templates.git_push_bookmark").map_err(|e| value_error(&e))
}

/// Reads the effective `templates.commit_summary` TEXT — the CLI's `get_string` in
/// `WorkspaceCommandHelper::new` (`cli_util.rs:1272` @ v0.46.0), the template its commit-summary
/// hints render. Its default `format_commit_summary_with_refs(…)` is jj-cli's own
/// ([`CLI_DEFAULTS`], the CLI's `config/templates.toml:4`).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a string (the key is named).
pub(crate) fn templates_commit_summary(config: &StackedConfig) -> Result<String, ConfigError> {
    config.get("templates.commit_summary").map_err(|e| value_error(&e))
}

/// Reads the effective `templates.op_summary` TEXT — the CLI's `get_string` in
/// `WorkspaceCommandHelper::new` (`cli_util.rs:2130` @ v0.48.0), the template the
/// "Restored to operation:" line renders. Its default is jj-cli's own ([`CLI_DEFAULTS`]).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a string (the key is named).
pub(crate) fn templates_op_summary(config: &StackedConfig) -> Result<String, ConfigError> {
    config.get("templates.op_summary").map_err(|e| value_error(&e))
}

/// Whether a non-default layer of `config` defines `templates.op_summary` — otherwise the
/// template is jj's default one.
pub(crate) fn op_summary_redefined(config: &StackedConfig) -> bool {
    config
        .layers()
        .iter()
        .filter(|layer| layer.source != ConfigSource::Default)
        .any(|layer| layer.look_up_item("templates.op_summary").ok().flatten().is_some())
}

/// Reads the effective `templates.commit_trailers` TEXT (Story 9.51) — the CLI's `get_string` in
/// `parse_trailers_template` (`description_util.rs:437` @ v0.46.0). Its default `''` (no trailers)
/// is jj-cli's own ([`CLI_DEFAULTS`]).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a string (the key is named).
pub(crate) fn templates_commit_trailers(config: &StackedConfig) -> Result<String, ConfigError> {
    config.get("templates.commit_trailers").map_err(|e| value_error(&e))
}

/// Reads the effective `templates.draft_commit_description` TEXT (Story 9.51) — the CLI's
/// `get_string` in `description_template` (`description_util.rs:502` @ v0.46.0). Its default
/// `builtin_draft_commit_description` is jj-cli's own ([`CLI_DEFAULTS`]).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a string (the key is named).
pub(crate) fn templates_draft_commit_description(config: &StackedConfig) -> Result<String, ConfigError> {
    config
        .get("templates.draft_commit_description")
        .map_err(|e| value_error(&e))
}

/// Reads the effective `templates.new_description` TEXT (Story 9.51) — the CLI's `get_string` in
/// `jj new` without `-m` (`new.rs:218` @ v0.46.0). Its default `''` (no description) is jj-cli's
/// own ([`CLI_DEFAULTS`]).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a string (the key is named).
pub(crate) fn templates_new_description(config: &StackedConfig) -> Result<String, ConfigError> {
    config.get("templates.new_description").map_err(|e| value_error(&e))
}

/// Reads the effective `templates.duplicate_description` TEXT (Story 9.9) — the CLI's
/// `get_string` in `jj duplicate` (`duplicate.rs:168-170` @ v0.46.0). Its default `description`
/// (the original's description) is jj-cli's own ([`CLI_DEFAULTS`]).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a string (the key is named).
pub(crate) fn templates_duplicate_description(config: &StackedConfig) -> Result<String, ConfigError> {
    config
        .get("templates.duplicate_description")
        .map_err(|e| value_error(&e))
}

/// Reads the effective `templates.revert_description` TEXT (Story 9.18) — the CLI's `get_string`
/// in `jj revert` (`revert.rs:132-134` @ v0.46.0). Its default (`Revert "<first line>"`, a blank
/// line, `This reverts commit <hex>.`) is jj-cli's own ([`CLI_DEFAULTS`]).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a string (the key is named).
pub(crate) fn templates_revert_description(config: &StackedConfig) -> Result<String, ConfigError> {
    config.get("templates.revert_description").map_err(|e| value_error(&e))
}

/// Reads the effective `revsets.short-prefixes` revset TEXT the way the CLI's
/// `load_short_prefixes_expression` does (`cli_util.rs:1115-1121` @ v0.46.0, Story 9.51): the key,
/// else — when it is ABSENT — `revsets.log`. An empty text is returned as is (disambiguation off).
///
/// # Errors
///
/// - [`ConfigError::Load`] — a value is not a string (the key is named).
pub(crate) fn revsets_short_prefixes(config: &StackedConfig) -> Result<String, ConfigError> {
    match config
        .get::<String>("revsets.short-prefixes")
        .optional()
        .map_err(|e| value_error(&e))?
    {
        Some(text) => Ok(text),
        None => config.get("revsets.log").map_err(|e| value_error(&e)),
    }
}

/// Reads the effective `git.push` (Story 9.20) the way the CLI's `get_default_push_remotes` does
/// (`push.rs:1111-1116` @ v0.46.0): a list of name patterns, else one pattern string, else
/// `None` (the key is unset; the CLI then falls back to the single remote, then `origin`).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is neither a list of strings nor a string.
pub(crate) fn git_push_remotes(config: &StackedConfig) -> Result<Option<Vec<String>>, ConfigError> {
    remote_name_patterns(config, "git.push")
}

/// Reads the effective `git.fetch` (Story 9.30) the way the CLI's `get_default_fetch_remotes`
/// does (`cli/src/commands/git/fetch.rs:267-290` @ v0.46.0): a list of name patterns, else one
/// pattern string, else `None` (the key is unset; the CLI then falls back to the single remote,
/// then `origin`).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is neither a list of strings nor a string.
pub(crate) fn git_fetch_remotes(config: &StackedConfig) -> Result<Option<Vec<String>>, ConfigError> {
    remote_name_patterns(config, "git.fetch")
}

/// `settings.get::<Vec<String>>(key)`, else `get_string(key).optional()` — the shared read of
/// `git.push` and `git.fetch`.
fn remote_name_patterns(config: &StackedConfig, key: &'static str) -> Result<Option<Vec<String>>, ConfigError> {
    if let Ok(list) = config.get::<Vec<String>>(key) {
        return Ok(Some(list));
    }
    match config.get::<String>(key) {
        Ok(text) => Ok(Some(vec![text])),
        Err(jj_lib::config::ConfigGetError::NotFound { .. }) => Ok(None),
        Err(e) => Err(value_error(&e)),
    }
}

/// Which per-remote fetch setting [`remote_fetch_expression`] reads.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) enum FetchField {
    /// `remotes.<name>.fetch-bookmarks`.
    Bookmarks,
    /// `remotes.<name>.fetch-tags`.
    Tags,
}

/// The CLI's `parse_remote_fetch_bookmarks` / `parse_remote_fetch_tags`
/// (`cli/src/revset_util.rs:437-461` @ v0.47.0) over [`remote_settings`] (Story 9.30): `remote`'s
/// `fetch-bookmarks` or `fetch-tags` parsed as a string expression, `None` when it is unset.
///
/// Returns a `jj_lib` type, which is why it is `pub(crate)` (FR-JJ-16).
///
/// # Errors
///
/// - [`ConfigError::Load`] — a `remotes.<name>` entry is not a table of the known string keys, or
///   the value does not parse (the CLI's ``Invalid `remotes.<remote>.fetch-bookmarks`: …``).
pub(crate) fn remote_fetch_expression(
    config: &StackedConfig,
    remote: &jj_lib::ref_name::RemoteName,
    field: FetchField,
) -> Result<Option<jj_lib::str_util::StringExpression>, ConfigError> {
    let Some(settings) = remote_settings(config, remote.as_str())? else {
        return Ok(None);
    };
    let (text, name) = match field {
        FetchField::Bookmarks => (settings.fetch_bookmarks, "fetch-bookmarks"),
        FetchField::Tags => (settings.fetch_tags, "fetch-tags"),
    };
    text.map(|text| parse_remote_string_expression(config, remote, &text, name))
        .transpose()
}

/// The effective `remotes.<remote>` settings (Story 9.20) — jj-lib's
/// `RemoteSettings::table_from_settings` (which the CLI's `settings.remote_settings()` calls,
/// `clone.rs:231` @ v0.46.0) read off the stack directly: EVERY remote's entry is read, so a
/// malformed entry of any remote refuses, as in the CLI; then `remote`'s entry, `None` without
/// one.
///
/// # Errors
///
/// - [`ConfigError::Load`] — a `remotes.<name>` entry is not a table of the known string keys.
pub(crate) fn remote_settings(
    config: &StackedConfig,
    remote: &str,
) -> Result<Option<jj_lib::settings::RemoteSettings>, ConfigError> {
    let mut found = None;
    let names: Vec<String> = config.table_keys("remotes").map(str::to_owned).collect();
    for name in names {
        let settings: jj_lib::settings::RemoteSettings =
            config.get(["remotes", name.as_str()]).map_err(|e| value_error(&e))?;
        if name == remote {
            found = Some(settings);
        }
    }
    Ok(found)
}

/// Reads the effective `split.legacy-bookmark-behavior` (Story 9.15) — the CLI's
/// `tx.settings().get_bool("split.legacy-bookmark-behavior")` in `jj split`
/// (`cli/src/commands/split.rs:502` @ v0.46.0), read only for a split WITHOUT `-o`/`-A`/`-B`.
/// Its default `true` is [`BUILTIN_CONFIG_TOML`]'s (the CLI's `config/misc.toml:67-68`).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a boolean (the key is named), or is missing from
///   every layer (impossible while the builtin layer is present).
pub(crate) fn split_legacy_bookmark_behavior(config: &StackedConfig) -> Result<bool, ConfigError> {
    config
        .get("split.legacy-bookmark-behavior")
        .map_err(|e| value_error(&e))
}

/// Reads the effective `ui.movement.edit` (Story 9.10) — the CLI's
/// `settings().get_bool("ui.movement.edit")` in `move_to_commit` (`cli/src/movement_util.rs` @
/// v0.46.0), read by `jj next` / `jj prev` right after the working-copy lookup. Its default
/// `false` is jj-cli's own ([`CLI_DEFAULTS`], the CLI's `config/misc.toml:51-52`).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a boolean (the key is named), or is missing from
///   every layer (impossible while jj-cli's defaults are present).
pub(crate) fn ui_movement_edit(config: &StackedConfig) -> Result<bool, ConfigError> {
    config.get("ui.movement.edit").map_err(|e| value_error(&e))
}

/// Reads the effective `experimental-advance-branches.enabled-branches` and `.disabled-branches`
/// (Story 9.49), in that order — the two `settings.get::<Vec<String>>` of the CLI's
/// `load_advance_bookmarks_matcher` (`cli/src/cli_util.rs:921-940` @ v0.46.0). Their defaults,
/// both empty, are [`BUILTIN_CONFIG_TOML`]'s (the CLI's `config/misc.toml:20-22`).
///
/// # Errors
///
/// - [`ConfigError::Load`] — a value is not a list of strings (the key is named), or is missing
///   from every layer (impossible while the builtin layer is present).
pub(crate) fn advance_branches(config: &StackedConfig) -> Result<(Vec<String>, Vec<String>), ConfigError> {
    let enabled = config
        .get("experimental-advance-branches.enabled-branches")
        .map_err(|e| value_error(&e))?;
    let disabled = config
        .get("experimental-advance-branches.disabled-branches")
        .map_err(|e| value_error(&e))?;
    Ok((enabled, disabled))
}

/// Reads the effective `snapshot.max-new-file-size` out of a loaded stack (Story 9.22).
///
/// Mirrors `snapshot_options_with_start_tracking_matcher` (`cli/src/cli_util.rs:1649-1654` @
/// v0.46.0): the value is a `HumanByteSize` — a plain integer or a `"<number><unit>"` string —
/// and `0` means UNLIMITED (`u64::MAX`), which is how a user switches the size gate off.
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is neither a non-negative integer nor a parseable size
///   string (the key is named), or is missing from every layer (impossible while the builtin
///   layer is present).
pub(crate) fn snapshot_max_new_file_size(config: &StackedConfig) -> Result<u64, ConfigError> {
    let jj_lib::settings::HumanByteSize(size) = config
        .get_value_with("snapshot.max-new-file-size", jj_lib::settings::HumanByteSize::try_from)
        .map_err(|e| value_error(&e))?;
    Ok(if size == 0 { u64::MAX } else { size })
}

/// Reads the effective `snapshot.auto-track` fileset TEXT out of a loaded stack (Story 9.22) —
/// the CLI's `settings().get_string("snapshot.auto-track")` (`cli/src/cli_util.rs:1637` @ v0.46.0).
/// Parsing it is the caller's job; a parse failure is a config fault there too.
///
/// # Errors
///
/// - [`ConfigError::Load`] — the value is not a string (the key is named), or is missing from
///   every layer (impossible while the builtin layer is present).
pub(crate) fn snapshot_auto_track(config: &StackedConfig) -> Result<String, ConfigError> {
    config.get("snapshot.auto-track").map_err(|e| value_error(&e))
}

// ── The three repo-config WRITERS ─────────────────────────────────────────────────
//
// `remove_remote_from_repo_config` / `rename_remote_in_repo_config` are ported verbatim from
// `cli/src/commands/git/mod.rs:195-262` @ v0.46.0 and `set_trunk_alias` from that file's
// `write_repo_presets` (`:156-193`), each minus its `ui.status` line (terminal UX — Zanshin
// replaces it; NFR-R-2). The effect those lines announce IS ported: Ralph's rule
// (2026-09-06) is that every on-disk, repo-side effect the CLI produces is required parity.
//
// The two remote writers resolve their file through `existing_repo_config_file` and can
// never create one; `set_trunk_alias` is paired with `new_repo_config_file`, which CREATES.
// See the module doc for why that asymmetry is the CLI's, not an oversight.

/// A repo-config write failure, or one that cannot happen, as the CLI's text without its label
/// ([`error_text`]): a save fault reads "Failed to write configuration file", then its causes.
///
/// One generic function rather than a closure per call site. Three of the instantiations are
/// unreachable through the public API:
/// - `set_value` fails when a middle node of the name is not a table or the target is a
///   non-inline table, `delete_value` on the latter. The remote writers write `trunk()` only
///   after [`trunk_symbol`] found it as a string, so its parents are tables; [`write_repo_presets`]
///   writes into a new repo's freshly created file, where the CLI `.expect`s "initial repo config
///   shouldn't have invalid values" (it would panic, Zanshin refuses); [`env_layer`] builds a
///   fresh layer of distinct keys.
/// - `getrandom::fill` only fails when the OS RNG is unavailable.
/// - The builtin layer parse in [`load_raw`] only fails if the compiled-in `BUILTIN_CONFIG_TOML`
///   is malformed (pinned by `builtin_config_layer_is_valid_toml`).
///
/// So a per-call-site closure would add lines no test can execute. Sharing one body means the
/// reachable instantiation ([`jj_lib::config::ConfigFileSaveError`] via the unwritable-file
/// tests) covers the same lines the unreachable ones would.
fn write_error<E: std::error::Error + 'static>(err: E) -> ConfigError {
    ConfigError::Load {
        reason: error_text(&err),
        hints: Vec::new(),
        fault: None,
    }
}

/// Loads the config file at `path` for editing — `ConfigFile::load_or_empty`: an absent file is
/// an empty document (jj-lib's schema header), never an error. The ONE load every writer of the
/// family uses (the three below and the Story 9.28 config verbs).
///
/// # Errors
///
/// - [`ConfigError::Load`] — the file exists but could not be read or is not valid TOML; the
///   path is named (in the hint or in the cause).
pub(crate) fn load_config_file(source: ConfigSource, path: &Path) -> Result<ConfigFile, ConfigError> {
    ConfigFile::load_or_empty(source, path).map_err(|e| file_error(&e))
}

/// Writes `file` back — `ConfigFile::save`, a `toml_edit` round trip that keeps comments and
/// formatting. The ONE save every writer of the family uses.
///
/// # Errors
///
/// - [`ConfigError::Load`] — the file could not be written; the io reason names it.
pub(crate) fn save_config_file(file: &ConfigFile) -> Result<(), ConfigError> {
    file.save().map_err(write_error)
}

/// Loads the repo-level config file at `path`, iff `path` is `Some` AND exists on disk.
///
/// The `.exists()` filter and the load are ONE step on purpose. `ConfigFile::load_or_empty`
/// answers a missing file with an empty document, and both writers below `save()`
/// unconditionally — so resolving a path and only loading it later, at save time, would
/// turn a file that vanished in between into a file this crate CREATED, which is exactly
/// what the ported helpers must never do.
///
/// Split from [`existing_repo_config_file`] so the writers can be unit-tested against a
/// tempfile path without standing up a [`Workspace`].
///
/// # Errors
///
/// - [`ConfigError::Load`] — the file exists but could not be read or is not valid TOML.
fn load_repo_config_file(path: Option<&Path>) -> Result<Option<ConfigFile>, ConfigError> {
    let Some(path) = path.filter(|p| p.exists()) else {
        return Ok(None);
    };
    Ok(Some(load_config_file(ConfigSource::Repo, path)?))
}

/// The repo-level config file this workspace READS, loaded, if it exists on disk.
///
/// Resolution is [`secure_config_path`] — the very same call [`add_secure_layer`] makes for
/// `ConfigSource::Repo` — so a writer built on this file can never rewrite a file the
/// session does not read. That includes the `Ok(None)` case where no `<config_dir>` can be
/// determined at all (no `$HOME`, no absolute `$XDG_CONFIG_HOME`): the whole rewrite then
/// vanishes silently — and it must, because [`add_secure_layer`] skips the repo LAYER under
/// exactly the same condition, so read and write stay consistent by construction.
///
/// This mirrors the CLI's `existing_repo_config_file` (`cli/src/config.rs:682-691`), which
/// wraps an ALREADY-LOADED repo layer and yields nothing when no file was loaded. Loading
/// here rather than inside the writer is what reproduces the CLI's ORDERING: its layer was
/// parsed at process start, so an unreadable or unparseable repo config makes it fail before
/// `git::remove_remote` writes anything. Callers therefore call this BEFORE they open their
/// transaction, and only a `save()` failure can still abort one.
///
/// # Errors
///
/// - [`ConfigError::Load`] — `.jj/repo/config-id` exists but is not exactly 20 ASCII hex
///   characters or could not be read; or the config file itself is unreadable or not valid
///   TOML.
pub(crate) fn existing_repo_config_file(workspace: &Workspace) -> Result<Option<ConfigFile>, ConfigError> {
    let root = ConfigEnv::from_env().root_config_dir();
    // `repo_path()` is jj-lib's already-resolved `.jj/repo` — see `load_for_workspace`.
    let path = SecureLayer::repo_at(workspace.repo_path().to_owned(), root.map(|r| r.join("repos"))).resolved_path()?;
    load_repo_config_file(path.as_deref())
}

/// The repo-level config file, CREATING it (and its `config-id`) when none exists yet.
///
/// The create-mode counterpart of [`load_repo_config_file`], resolved through the family's one
/// create-mode resolver, [`SecureLayer::create_path`] — which the Story 9.28 config verbs use
/// for the repo AND the workspace layer. `repo_dir` is `.jj/repo`; `root_config_dir` is
/// `<config_dir>/jj/repos`, the very directory [`secure_config_path`] joins the id onto, so
/// the file this creates is the file every later READ resolves. `None` for the root — no
/// `$HOME` and no absolute `$XDG_CONFIG_HOME` — yields `Ok(None)` and writes nothing at all,
/// which is both the CLI's "we couldn't find the user's home directory, so we skip this step"
/// branch in `write_repo_presets` and the condition under which [`add_secure_layer`] skips
/// the repo layer. Read and write therefore stay consistent even on such a machine.
///
/// `SecureConfig::load_config` does the whole CLI-side layout: it generates the id, creates
/// `<root>/<id>/`, writes `metadata.binpb`, and writes `.jj/repo/config-id` atomically; the RNG
/// is seeded as [`SecureLayer::create_path`] describes.
///
/// Split from [`new_repo_config_file`] so it can be unit-tested against plain temp dirs
/// without standing up a [`Workspace`], exactly as [`load_repo_config_file`] is.
///
/// # Errors
///
/// - [`ConfigError::Load`] — the OS RNG failed, the secure-config directory could not be
///   created or written, or an already-present config file is unreadable / not valid TOML.
fn create_repo_config_file(
    repo_dir: &Path,
    root_config_dir: Option<&Path>,
    randomness_seed: Option<u64>,
) -> Result<Option<ConfigFile>, ConfigError> {
    // `load_config` generates the file when none exists, so the path is `Some` whenever a root
    // is known. Mapping rather than matching — the shape the CLI's own `new_repo_config_file`
    // uses — keeps the impossible `None` from becoming a branch no test could execute.
    create_repo_config_path(repo_dir, root_config_dir, randomness_seed)?
        .map(|path| load_config_file(ConfigSource::Repo, &path))
        .transpose()
}

/// The path step of [`create_repo_config_file`] — the CLI's create-forcing `repo_config_path`:
/// creates the secure directory and `config-id`, not the file.
///
/// # Errors
///
/// - [`ConfigError::Load`] — as [`SecureLayer::create_path`].
fn create_repo_config_path(
    repo_dir: &Path,
    root_config_dir: Option<&Path>,
    randomness_seed: Option<u64>,
) -> Result<Option<PathBuf>, ConfigError> {
    SecureLayer::repo_at(repo_dir.to_owned(), root_config_dir.map(Path::to_owned)).create_path(randomness_seed)
}

/// `workspace`'s `.jj/repo` (jj-lib's already-resolved path — see `load_for_workspace`), the
/// `<config_dir>/jj/repos` root and the randomness seed, from the process environment.
fn repo_config_inputs(workspace: &Workspace) -> (&Path, Option<PathBuf>, Option<u64>) {
    let env = ConfigEnv::from_env();
    let root = env.root_config_dir().map(|r| r.join("repos"));
    (workspace.repo_path(), root, env.randomness_seed())
}

/// The repo-level config file of `workspace`, created if it does not exist.
///
/// The create-mode sibling of [`existing_repo_config_file`], resolving through the same
/// `<config_dir>/jj/repos` root. Mirrors the CLI's `new_repo_config_file`
/// (`cli/src/config.rs:581-587` @ v0.46.0), which likewise pairs the create-forcing
/// `repo_config_path` with `ConfigFile::load_or_empty`.
///
/// # Errors
///
/// - [`ConfigError::Load`] — the secure-config directory could not be created or written, or
///   an already-present config file is unreadable or not valid TOML.
pub(crate) fn new_repo_config_file(workspace: &Workspace) -> Result<Option<ConfigFile>, ConfigError> {
    let (repo_dir, root, seed) = repo_config_inputs(workspace);
    create_repo_config_file(repo_dir, root.as_deref(), seed)
}

/// The path half of [`new_repo_config_file`] — the CLI's create-forcing `repo_config_path`, for
/// a caller that maps the path, load and save faults apart as the CLI does
/// (`cli/src/commands/git/mod.rs:155-193` @ v0.47.0). `Ok(None)` iff no `<config_dir>` is known.
///
/// # Errors
///
/// - [`ConfigError::Load`] — the secure-config directory could not be created or written: the
///   CLI's "Failed to determine the secure config for a repo" with its causes.
pub(crate) fn new_repo_config_path(workspace: &Workspace) -> Result<Option<PathBuf>, ConfigError> {
    let (repo_dir, root, seed) = repo_config_inputs(workspace);
    create_repo_config_path(repo_dir, root.as_deref(), seed)
}

/// The repo-level presets `jj git clone` and `jj git init` write — the fields of the CLI's
/// `RepoPresets` (`cli/src/commands/git/mod.rs:135-153` @ v0.46.0).
#[derive(Debug, Clone, Copy)]
pub(crate) struct RepoPresets<'a> {
    /// The remote the fetch presets belong to.
    pub(crate) remote: &'a str,
    /// `remotes.<remote>.fetch-bookmarks` — clone's `-b` texts (`Some(&[])` when only `-t` was
    /// given); `None` writes nothing.
    pub(crate) fetch_bookmarks: Option<&'a [String]>,
    /// `remotes.<remote>.fetch-tags` — clone's `-t` texts, as above.
    pub(crate) fetch_tags: Option<&'a [String]>,
    /// `revset-aliases.'trunk()'` — the rendered `<bookmark>@<remote>` symbol.
    pub(crate) trunk: Option<&'a str>,
}

impl RepoPresets<'_> {
    /// Whether nothing is to be written — the CLI's `is_default` (`mod.rs:143-153`).
    fn is_default(self) -> bool {
        self.fetch_bookmarks.is_none() && self.fetch_tags.is_none() && self.trunk.is_none()
    }
}

/// The CLI's `join_string_expressions` (`cli/src/commands/git/mod.rs:276-281` @ v0.46.0): the
/// texts joined by `" | "` (no parentheses — `|` is the weakest operator), `"~*"` (no matches)
/// for an empty list.
fn join_string_expressions(exprs: &[String]) -> String {
    if exprs.is_empty() {
        "~*".to_owned()
    } else {
        exprs.join(" | ")
    }
}

/// Saves the presets to the repo-level config file — the CLI's `write_repo_presets`
/// (`cli/src/commands/git/mod.rs:155-193` @ v0.46.0) minus its `ui.status` line.
///
/// Default presets write nothing and do not even resolve the file — the CLI's "Don't initialize
/// config directory" early return — which is why the file comes from `file`, a loader called
/// only when something is to be written ([`new_repo_config_file`] in production). The loader's
/// `None` (no `<config_dir>` could be determined) is the CLI's "couldn't find the user's home
/// directory" skip: nothing is written.
///
/// # Errors
///
/// - [`ConfigError::Load`] — the loader failed, the file could not be written back, or a
///   preset's parent (`remotes.<name>`, `revset-aliases`) is not a table; the node is named and
///   nothing is saved. The last is not reachable through the public API: the file is a new repo's
///   fresh file.
pub(crate) fn write_repo_presets(
    file: impl FnOnce() -> Result<Option<ConfigFile>, ConfigError>,
    presets: RepoPresets<'_>,
) -> Result<(), ConfigError> {
    if presets.is_default() {
        return Ok(());
    }
    let Some(mut file) = file()? else {
        return Ok(());
    };
    if let Some(exprs) = presets.fetch_bookmarks {
        file.set_value(
            ["remotes", presets.remote, "fetch-bookmarks"],
            join_string_expressions(exprs),
        )
        .map_err(write_error)?;
    }
    if let Some(exprs) = presets.fetch_tags {
        file.set_value(
            ["remotes", presets.remote, "fetch-tags"],
            join_string_expressions(exprs),
        )
        .map_err(write_error)?;
    }
    if let Some(symbol) = presets.trunk {
        file.set_value(TRUNK_CONFIG_NAME, symbol).map_err(write_error)?;
    }
    save_config_file(&file)
}

/// Writes `revset-aliases.'trunk()' = <symbol>` — the one preset `jj git init`'s External flow
/// sets (`maybe_set_repository_level_trunk_alias`): [`write_repo_presets`] with the trunk alone.
///
/// `file` is the repo-level file to write: in production `Some`, loaded by the conversion's
/// `write_trunk_alias` from [`new_repo_config_path`]'s path, which skips the call when no
/// `<config_dir>` is known. `None` is a no-op that creates nothing.
///
/// # Errors
///
/// - [`ConfigError::Load`] — the file could not be written back.
pub(crate) fn set_trunk_alias(file: Option<ConfigFile>, symbol: &str) -> Result<(), ConfigError> {
    write_repo_presets(
        || Ok(file),
        RepoPresets {
            remote: "",
            fetch_bookmarks: None,
            fetch_tags: None,
            trunk: Some(symbol),
        },
    )
}

/// The `trunk()` alias's value as `(bookmark, remote)`, iff it is a PLAIN remote symbol.
///
/// Mirrors the CLI's `get_trunk_symbol` (`mod.rs:264-274`): look the item up, require a
/// string, parse it as a revset program, and accept only [`jj_lib::revset::ExpressionKind`]
/// `::RemoteSymbol`. Everything else — a missing alias, a non-string value, a compound
/// expression such as `latest(main@origin)`, an unparseable one — yields `None`, so the
/// alias is left exactly as the user wrote it. Rewriting anything richer would mean editing
/// a revset the user composed by hand, which the CLI declines to do too.
fn trunk_symbol(layer: &ConfigLayer) -> Option<(String, String)> {
    let item = layer.look_up_item(TRUNK_CONFIG_NAME).ok().flatten()?;
    let node = jj_lib::revset::parse_program(item.as_str()?).ok()?;
    match node.kind {
        jj_lib::revset::ExpressionKind::RemoteSymbol(symbol) => {
            let RemoteRefSymbolBuf { name, remote } = symbol;
            Some((name.into_string(), remote.into_string()))
        }
        _ => None,
    }
}

/// Drops `remote`'s repo-config presets — the CLI's `remove_remote_from_repo_config`.
///
/// Two edits and no more: `[remotes.<remote>]` is removed, and `revset-aliases.'trunk()'`
/// is DELETED when it is a plain remote symbol naming `remote`. Both are keyed on the
/// REMOTE name alone — the alias's bookmark half is never compared, because the alias
/// becomes meaningless the moment its remote is gone, whatever bookmark it named.
///
/// Deleting the alias makes the REPO layer stop defining `trunk()`; what then applies is
/// whatever the remaining stack resolves to — the builtin, unless the workspace or user
/// layer defines a `trunk()` of its own, which still wins. Only the repo layer is written,
/// exactly as in the CLI.
///
/// `file` is [`existing_repo_config_file`]'s answer: `None` means no repo-level config file
/// exists, and then this is a no-op that creates nothing.
///
/// # Errors
///
/// - [`ConfigError::Load`] — the file could not be written back.
pub(crate) fn remove_remote_from_repo_config(file: Option<ConfigFile>, remote: &str) -> Result<(), ConfigError> {
    let Some(mut file) = file else {
        return Ok(());
    };

    // [remotes.<remote>]
    if let Some(remotes_item) = file.data_mut().as_table_mut().get_mut("remotes") {
        // `as_table_like_mut`, not `as_table_mut`: it also covers the inline spelling
        // `remotes = { origin = { … } }`, exactly as the CLI does.
        if let Some(remotes_table) = remotes_item.as_table_like_mut() {
            remotes_table.remove(remote);
        }
    }

    // trunk = <name>@<remote>
    if let Some((_, old_remote)) = trunk_symbol(file.layer()) {
        if old_remote == remote {
            file.delete_value(TRUNK_CONFIG_NAME).map_err(write_error)?;
        }
    }

    // Saved unconditionally, as the CLI does: `toml_edit` round-trips the document
    // byte-for-byte, so a no-edit save changes only the file's mtime, and auditing when a
    // save is "needed" would be more code for less parity.
    save_config_file(&file)
}

/// Re-points `old`'s repo-config presets at `new` — the CLI's
/// `rename_remote_in_repo_config`.
///
/// The mirror image of [`remove_remote_from_repo_config`]: `[remotes.<old>]` is re-inserted
/// as `[remotes.<new>]` (value untouched), and a plain-remote-symbol `trunk()` naming `old`
/// is REWRITTEN to name `new`, keeping its bookmark. Same remote-name-only keying, same
/// hands-off treatment of any richer expression, same repo-layer-only reach.
///
/// # Errors
///
/// - [`ConfigError::Load`] — the file could not be written back.
pub(crate) fn rename_remote_in_repo_config(file: Option<ConfigFile>, old: &str, new: &str) -> Result<(), ConfigError> {
    let Some(mut file) = file else {
        return Ok(());
    };

    // [remotes.<old>] -> [remotes.<new>]
    if let Some(remotes_item) = file.data_mut().as_table_mut().get_mut("remotes") {
        if let Some(remotes_table) = remotes_item.as_table_like_mut() {
            if let Some(old_item) = remotes_table.remove(old) {
                remotes_table.insert(new, old_item);
            }
        }
    }

    // trunk = <name>@<old> -> <name>@<new>
    if let Some((bookmark, old_remote)) = trunk_symbol(file.layer()) {
        if old_remote == old {
            let new_symbol = RemoteRefSymbolBuf {
                name: bookmark.into(),
                remote: new.into(),
            };
            // `Display` quotes and escapes the way jj's own revset syntax needs.
            file.set_value(TRUNK_CONFIG_NAME, new_symbol.to_string())
                .map_err(write_error)?;
        }
    }

    save_config_file(&file)
}

#[cfg(test)]
mod tests {
    use std::ffi::OsString;

    use super::{
        add_secure_layer, create_repo_config_file, env_base_layer, env_overrides_layer, fingerprint_with,
        fix_up_layers, fix_up_secure_config, git_import_options, is_valid_config_id, load_repo_config_file, load_with,
        platform_config_dir, remove_remote_from_repo_config, rename_remote_in_repo_config, secure_config_path,
        set_trunk_alias, settings_from, snapshot_auto_track, snapshot_max_new_file_size,
        split_legacy_bookmark_behavior, stamp, system_config_paths, ui_movement_edit, user_config_paths, user_email,
        write_repo_presets, ConfigEnv, RepoPresets, SecureLayer, WorkspacePaths, BUILTIN_CONFIG_TOML, CLI_DEFAULTS,
    };
    use crate::cli_command::NO_COMMAND;
    use jj_lib::config::{ConfigFile, ConfigLayer, ConfigSource, StackedConfig};
    use std::collections::HashMap;
    use std::path::{Path, PathBuf};

    /// A snapshot with NOTHING in it: no config dir, no home, `JJ_CONFIG=""` (user discovery
    /// and the system layer both off — exactly as the suite pins it), an empty environment and
    /// no `whoami` values. Tests switch on only what they exercise.
    fn bare_env() -> ConfigEnv {
        ConfigEnv {
            config_dir: None,
            home_dir: None,
            jj_config: Some(OsString::new()),
            environment: HashMap::new(),
            system_config_dir: None,
            hostname: None,
            username: None,
        }
    }

    fn env_with(vars: &[(&str, &str)]) -> ConfigEnv {
        ConfigEnv {
            environment: vars.iter().map(|(k, v)| ((*k).to_owned(), (*v).to_owned())).collect(),
            ..bare_env()
        }
    }

    fn paths<'a>(repo_path: &'a Path, workspace_root: &'a Path) -> WorkspacePaths<'a> {
        WorkspacePaths {
            repo_path,
            workspace_root,
        }
    }

    /// The string value of `name` in a single layer, if any.
    fn layer_str(layer: &ConfigLayer, name: &'static str) -> Option<String> {
        layer
            .look_up_item(name)
            .ok()
            .flatten()
            .and_then(|item| item.as_str().map(ToOwned::to_owned))
    }

    #[test]
    fn builtin_config_layer_is_valid_toml() {
        let layer = ConfigLayer::parse(ConfigSource::Default, BUILTIN_CONFIG_TOML);
        assert!(layer.is_ok(), "the builtin layer must parse: {layer:?}");
    }

    /// Stories 9.51 and 9.54: every jj-cli default layer is in the stack, below Zanshin's builtin
    /// layer — the template aliases (the draft template included), the `templates.*` keys, the
    /// diff options the engine reads and the keys no verb reads (`ui.color`), with jj-cli's
    /// values; `revsets.log` is jj-cli's `builtin_log()`.
    /// Story 9.54 review: the builtin layer sits ABOVE jj-cli's defaults, so a key there that
    /// drifted from jj-cli's value after a pin bump would silently override it. Every builtin key
    /// must equal jj-cli's default.
    #[test]
    fn every_builtin_key_repeats_jj_clis_default() {
        fn leaves(table: &jj_lib::config::ConfigTableLike<'_>, path: &mut Vec<String>, out: &mut Vec<Vec<String>>) {
            for (key, item) in table.iter() {
                path.push(key.to_owned());
                match item.as_table_like() {
                    Some(sub) => leaves(sub, path, out),
                    None => out.push(path.clone()),
                }
                path.pop();
            }
        }
        fn normalized(value: &jj_lib::config::ConfigValue) -> String {
            value.as_str().map_or_else(
                || {
                    let mut value = value.clone();
                    value.decor_mut().clear();
                    value.to_string()
                },
                |text| format!("{text:?}"),
            )
        }
        let builtin = ConfigLayer::parse(ConfigSource::Default, BUILTIN_CONFIG_TOML).expect("parses");
        let mut cli = StackedConfig::empty();
        for layer in CLI_DEFAULTS.iter() {
            cli.add_layer(std::sync::Arc::clone(layer));
        }
        let mut paths = Vec::new();
        leaves(builtin.data.as_table(), &mut Vec::new(), &mut paths);
        assert!(paths.len() > 20, "{paths:?}");
        for path in paths {
            let keys: Vec<&str> = path.iter().map(String::as_str).collect();
            let ours = builtin
                .look_up_item(keys.as_slice())
                .expect("a value")
                .and_then(|item| item.as_value())
                .expect("present");
            let theirs = cli
                .get_value(keys.as_slice())
                .unwrap_or_else(|e| panic!("{path:?}: {e}"));
            assert_eq!(normalized(ours), normalized(&theirs), "{path:?}");
        }
    }

    #[test]
    fn every_jj_cli_default_layer_sits_below_the_builtin_layer() {
        assert_eq!(CLI_DEFAULTS.len(), jj_cli::config::default_config_layers().len());
        assert!(CLI_DEFAULTS.iter().all(|layer| layer.source == ConfigSource::Default));
        let config = load_with(&bare_env(), None, NO_COMMAND).expect("loads");
        let layers = config.layers();
        let ours = ConfigLayer::parse(ConfigSource::Default, BUILTIN_CONFIG_TOML)
            .expect("parses")
            .data
            .to_string();
        let builtin = layers
            .iter()
            .position(|layer| layer.data.to_string() == ours)
            .expect("the builtin layer");
        let cli = layers
            .iter()
            .position(|layer| layer.look_up_table("template-aliases").ok().flatten().is_some())
            .expect("a jj-cli layer");
        assert!(cli < builtin, "jj-cli's defaults sit below Zanshin's builtin layer");

        let aliases = config.get_table("template-aliases").expect("a table");
        assert!(aliases.contains_key("builtin_draft_commit_description"));
        assert_eq!(
            aliases
                .get("default_commit_description")
                .and_then(jj_lib::config::ConfigItem::as_str),
            Some("\"\"")
        );
        assert!(aliases.contains_key("format_signed_off_by_trailer(commit)"));
        assert_eq!(config.get::<i64>("diff.color-words.context").expect("an integer"), 3);
        assert!(config.get::<i64>("diff.color-words.max-inline-alternation").is_ok());
        assert!(config.get::<String>("diff.color-words.conflict").is_ok());
        assert_eq!(config.get::<String>("ui.color").expect("a string"), "auto");
        assert_eq!(
            config
                .get::<String>("templates.duplicate_description")
                .expect("a string"),
            "description"
        );
        assert_eq!(config.get::<String>("revsets.log").expect("a string"), "builtin_log()");
        assert_eq!(super::templates_commit_trailers(&config).expect("string"), "");
        assert_eq!(super::templates_new_description(&config).expect("string"), "");
        assert_eq!(
            super::templates_draft_commit_description(&config).expect("string"),
            "builtin_draft_commit_description"
        );
        assert_eq!(
            super::templates_git_push_bookmark(&config).expect("string"),
            r#""push-" ++ change_id.short()"#
        );
    }

    /// Story 9.51: `revsets.short-prefixes` falls back to `revsets.log` only when ABSENT.
    #[test]
    fn short_prefixes_falls_back_to_the_log_revset_only_when_absent() {
        let mut config = load_with(&bare_env(), None, NO_COMMAND).expect("loads");
        assert_eq!(super::revsets_short_prefixes(&config).expect("string"), "builtin_log()");
        let mut user = ConfigLayer::empty(ConfigSource::User);
        user.set_value("revsets.short-prefixes", "").expect("set");
        config.add_layer(user);
        assert_eq!(super::revsets_short_prefixes(&config).expect("string"), "");
        let mut bad = ConfigLayer::empty(ConfigSource::User);
        bad.set_value("revsets.short-prefixes", 1).expect("set");
        config.add_layer(bad);
        assert!(super::revsets_short_prefixes(&config).is_err());
    }

    /// Story 9.36: everything `from_env` derives comes from ONE environment snapshot — a
    /// non-UTF-8 value stays out of `environment`, a non-UTF-8 `JJ_CONFIG` counts as unset (the
    /// CLI's UTF-8 `var(..).ok()`), and `$USER` backs a missing `whoami` username.
    #[test]
    fn the_config_env_is_derived_from_one_environment_snapshot() {
        use std::os::unix::ffi::OsStringExt as _;

        let snapshot = |vars: &[(&str, OsString)]| -> crate::environment::EnvMap {
            vars.iter().map(|(k, v)| (OsString::from(k), v.clone())).collect()
        };
        let raw = OsString::from_vec(vec![b'x', 0xff]);
        let vars = snapshot(&[
            ("HOME", OsString::from("/nonexistent-zanshin-home")),
            ("XDG_CONFIG_HOME", OsString::from("/xdg")),
            ("USER", OsString::from("env-user")),
            ("JJ_CONFIG", raw.clone()),
            ("RAW", raw),
        ]);
        let env = ConfigEnv::from_vars(&vars, Some("host".to_owned()), None);
        assert_eq!(env.home_dir.as_deref(), Some(Path::new("/nonexistent-zanshin-home")));
        assert_eq!(env.config_dir.as_deref(), Some(Path::new("/xdg")));
        assert_eq!(env.jj_config, None, "a non-UTF-8 JJ_CONFIG counts as unset");
        assert_eq!(env.hostname.as_deref(), Some("host"));
        assert_eq!(env.username.as_deref(), Some("env-user"), "the $USER fallback");
        assert_eq!(env.environment.get("USER").map(String::as_str), Some("env-user"));
        assert!(
            !env.environment.contains_key("RAW") && !env.environment.contains_key("JJ_CONFIG"),
            "non-UTF-8 values are dropped: {:?}",
            env.environment
        );

        let pinned = snapshot(&[("JJ_CONFIG", OsString::new()), ("USER", OsString::from("env-user"))]);
        let env = ConfigEnv::from_vars(&pinned, None, Some("whoami-user".to_owned()));
        assert_eq!(env.jj_config, Some(OsString::new()), "an empty JJ_CONFIG is set");
        assert_eq!(env.username.as_deref(), Some("whoami-user"), "whoami wins over $USER");
        assert_eq!((env.home_dir, env.config_dir), (None, None));
    }

    // ── snapshot.* readers (Story 9.22) ───────────────────────────────────────

    /// The builtin stack with `toml` layered on top as the user layer.
    fn stack_with(toml: &str) -> StackedConfig {
        let mut config = load_with(&bare_env(), None, NO_COMMAND).expect("the bare stack loads");
        config.add_layer(ConfigLayer::parse(ConfigSource::User, toml).expect("valid test TOML"));
        config
    }

    /// Story 5.10: the `diff.color-words.*` keys default to the CLI's values, `-1` is unlimited, a
    /// user layer wins, and another negative limit or an unknown conflict method refuses naming
    /// the key.
    #[test]
    fn color_words_options_default_to_the_cli_and_refuse_bad_values() {
        use super::{diff_color_words, ColorWordsOptions, ConflictDiffMethod};
        let config = load_with(&bare_env(), None, NO_COMMAND).expect("the bare stack loads");
        assert_eq!(
            diff_color_words(&config).expect("builtin"),
            ColorWordsOptions {
                context: 3,
                max_inline_alternation: Some(3),
                conflict: ConflictDiffMethod::Materialize,
            }
        );
        let user = stack_with(
            "diff.color-words.context = 1\ndiff.color-words.max-inline-alternation = -1\n\
             diff.color-words.conflict = \"pair\"\n",
        );
        assert_eq!(
            diff_color_words(&user).expect("user"),
            ColorWordsOptions {
                context: 1,
                max_inline_alternation: None,
                conflict: ConflictDiffMethod::Pair,
            }
        );
        let negative = diff_color_words(&stack_with("diff.color-words.max-inline-alternation = -2\n"))
            .expect_err("-2 is out of range");
        assert!(
            negative.to_string().contains("diff.color-words.max-inline-alternation"),
            "{negative}"
        );
        let method =
            diff_color_words(&stack_with("diff.color-words.conflict = \"x\"\n")).expect_err("an unknown method");
        assert!(method.to_string().contains("diff.color-words.conflict"), "{method}");
    }

    /// Story 9.19: the two `bookmark advance` revsets and the list's sort keys default to the
    /// CLI's values, a user layer wins, and a wrong type refuses naming the key.
    #[test]
    fn bookmark_knobs_default_to_the_cli_builtins_and_read_the_user_layer() {
        use crate::bookmarks::BookmarkSortKey as K;
        let config = load_with(&bare_env(), None, NO_COMMAND).expect("the bare stack loads");
        assert_eq!(super::revsets_bookmark_advance_to(&config).expect("builtin"), "@");
        assert_eq!(
            super::revsets_bookmark_advance_from(&config).expect("builtin"),
            "heads(::to & bookmarks())"
        );
        assert_eq!(super::ui_bookmark_list_sort_keys(&config).expect("builtin"), [K::Name]);
        assert_eq!(super::ui_tag_list_sort_keys(&config).expect("builtin"), [K::Name]);
        assert_eq!(
            super::ui_tag_list_sort_keys(&stack_with("ui.tag-list-sort-keys = [\"committer-date-\"]")).expect("user"),
            [K::CommitterDateDesc]
        );
        let super::ConfigError::Load { reason, .. } =
            super::ui_tag_list_sort_keys(&stack_with("ui.tag-list-sort-keys = [\"bogus\"]")).expect_err("refused");
        assert!(reason.contains("ui.tag-list-sort-keys"), "{reason}");

        let user = stack_with(
            "revsets.bookmark-advance-to = \"@-\"\nrevsets.bookmark-advance-from = \"to\"\n\
             ui.bookmark-list-sort-keys = [\"author-date-\", \"name-\", \"committer-email\"]",
        );
        assert_eq!(super::revsets_bookmark_advance_to(&user).expect("user"), "@-");
        assert_eq!(super::revsets_bookmark_advance_from(&user).expect("user"), "to");
        assert_eq!(
            super::ui_bookmark_list_sort_keys(&user).expect("user"),
            [K::AuthorDateDesc, K::NameDesc, K::CommitterEmail]
        );

        for (toml, key) in [
            ("revsets.bookmark-advance-to = 1", "revsets.bookmark-advance-to"),
            ("revsets.bookmark-advance-from = 1", "revsets.bookmark-advance-from"),
        ] {
            let wrong = stack_with(toml);
            let reader = if key.ends_with("-to") {
                super::revsets_bookmark_advance_to
            } else {
                super::revsets_bookmark_advance_from
            };
            let super::ConfigError::Load { reason, .. } = reader(&wrong).expect_err("not a string");
            assert!(reason.contains(key), "{reason}");
        }
    }

    /// Story 9.19: `parse_sort_keys`' three refusals, with the CLI's texts.
    #[test]
    fn bookmark_list_sort_keys_refuse_with_the_clis_messages() {
        for (toml, message) in [
            (
                "ui.bookmark-list-sort-keys = \"name\"",
                "Expected an array of sort keys as strings",
            ),
            ("ui.bookmark-list-sort-keys = [1]", "Expected sort key as a string"),
            ("ui.bookmark-list-sort-keys = [\"bogus\"]", "invalid variant: bogus"),
        ] {
            let super::ConfigError::Load { reason, .. } =
                super::ui_bookmark_list_sort_keys(&stack_with(toml)).expect_err("refused");
            assert!(reason.contains("ui.bookmark-list-sort-keys"), "{reason}");
            assert!(reason.contains(message), "{reason}");
        }
    }

    #[test]
    fn snapshot_knobs_default_to_the_cli_builtins() {
        let config = load_with(&bare_env(), None, NO_COMMAND).expect("the bare stack loads");
        assert_eq!(snapshot_max_new_file_size(&config).expect("builtin size"), 1024 * 1024);
        assert_eq!(snapshot_auto_track(&config).expect("builtin fileset"), "all()");
    }

    #[test]
    fn snapshot_max_new_file_size_reads_integers_and_unit_strings() {
        let plain = stack_with("snapshot.max-new-file-size = 10");
        assert_eq!(snapshot_max_new_file_size(&plain).expect("an integer"), 10);
        let unit = stack_with("snapshot.max-new-file-size = \"2KiB\"");
        assert_eq!(snapshot_max_new_file_size(&unit).expect("a unit string"), 2048);
    }

    /// `0` is the CLI's "no limit" (`cli_util.rs:1652-1654`), not "refuse every new file".
    #[test]
    fn snapshot_max_new_file_size_zero_means_unlimited() {
        let config = stack_with("snapshot.max-new-file-size = 0");
        assert_eq!(snapshot_max_new_file_size(&config).expect("zero"), u64::MAX);
    }

    #[test]
    fn wrong_typed_snapshot_knobs_refuse_naming_the_key() {
        let size = stack_with("snapshot.max-new-file-size = \"lots\"");
        let super::ConfigError::Load { reason, .. } = snapshot_max_new_file_size(&size).expect_err("not a size");
        assert!(reason.contains("snapshot.max-new-file-size"), "{reason}");
        let track = stack_with("snapshot.auto-track = 1");
        let super::ConfigError::Load { reason, .. } = snapshot_auto_track(&track).expect_err("not a string");
        assert!(reason.contains("snapshot.auto-track"), "{reason}");
    }

    /// Story 9.15: `split.legacy-bookmark-behavior` defaults to the CLI's `true`, a user's
    /// `false` wins, and a wrong type refuses naming the key.
    #[test]
    fn split_legacy_bookmark_behavior_defaults_true_and_reads_the_user_layer() {
        let config = load_with(&bare_env(), None, NO_COMMAND).expect("the bare stack loads");
        assert!(split_legacy_bookmark_behavior(&config).expect("builtin bool"));
        let off = stack_with("split.legacy-bookmark-behavior = false");
        assert!(!split_legacy_bookmark_behavior(&off).expect("user bool"));
        let wrong = stack_with("split.legacy-bookmark-behavior = \"yes\"");
        let super::ConfigError::Load { reason, .. } = split_legacy_bookmark_behavior(&wrong).expect_err("not a bool");
        assert!(reason.contains("split.legacy-bookmark-behavior"), "{reason}");
    }

    /// Story 9.10: `ui.movement.edit` defaults to the CLI's `false`, a user's `true` wins, and a
    /// wrong type refuses naming the key.
    #[test]
    fn ui_movement_edit_defaults_false_and_reads_the_user_layer() {
        let config = load_with(&bare_env(), None, NO_COMMAND).expect("the bare stack loads");
        assert!(!ui_movement_edit(&config).expect("jj-cli's default bool"));
        assert!(ui_movement_edit(&stack_with("ui.movement.edit = true")).expect("user bool"));
        let wrong = stack_with("ui.movement.edit = \"yes\"");
        let super::ConfigError::Load { reason, .. } = ui_movement_edit(&wrong).expect_err("not a bool");
        assert!(reason.contains("ui.movement.edit"), "{reason}");
    }

    /// Story 9.49: both advance lists default to the CLI's `[]`, a user's list wins, and a
    /// wrong type refuses naming the key.
    #[test]
    fn advance_branches_default_empty_and_read_the_user_layer() {
        let config = load_with(&bare_env(), None, NO_COMMAND).expect("the bare stack loads");
        assert_eq!(
            super::advance_branches(&config).expect("builtin lists"),
            (vec![], vec![])
        );
        let set = stack_with("experimental-advance-branches.enabled-branches = [\"*\"]\nexperimental-advance-branches.disabled-branches = [\"main\"]");
        assert_eq!(
            super::advance_branches(&set).expect("user lists"),
            (vec!["*".to_owned()], vec!["main".to_owned()])
        );
        let wrong = stack_with("experimental-advance-branches.enabled-branches = \"*\"");
        let super::ConfigError::Load { reason, .. } = super::advance_branches(&wrong).expect_err("not a list");
        assert!(
            reason.contains("experimental-advance-branches.enabled-branches"),
            "{reason}"
        );
        let wrong = stack_with("experimental-advance-branches.disabled-branches = 1");
        let super::ConfigError::Load { reason, .. } = super::advance_branches(&wrong).expect_err("not a list");
        assert!(
            reason.contains("experimental-advance-branches.disabled-branches"),
            "{reason}"
        );
    }

    // ── Platform config dir ───────────────────────────────────────────────────

    #[test]
    fn platform_config_dir_prefers_an_absolute_xdg_config_home() {
        let dir = platform_config_dir(Some(Path::new("/custom/cfg")), Some(Path::new("/home/u")));
        assert_eq!(dir, Some(PathBuf::from("/custom/cfg")));
    }

    #[test]
    fn platform_config_dir_ignores_a_relative_xdg_config_home() {
        let dir = platform_config_dir(Some(Path::new("relative/cfg")), Some(Path::new("/home/u")));
        assert_eq!(dir, Some(PathBuf::from("/home/u/.config")));
    }

    #[test]
    fn platform_config_dir_falls_back_to_home_dot_config() {
        assert_eq!(
            platform_config_dir(None, Some(Path::new("/home/u"))),
            Some(PathBuf::from("/home/u/.config"))
        );
    }

    #[test]
    fn platform_config_dir_without_home_is_unknown() {
        assert_eq!(platform_config_dir(None, None), None);
        assert_eq!(platform_config_dir(Some(Path::new("rel")), None), None);
    }

    // ── User-config discovery ─────────────────────────────────────────────────

    #[test]
    fn jj_config_replaces_discovery_and_keeps_entry_order() {
        let paths = user_config_paths(
            Some(&OsString::from("/a/one.toml:/b/two.toml")),
            Some(Path::new("/home/u/.config")),
            Some(Path::new("/home/u")),
        );
        assert_eq!(
            paths,
            vec![PathBuf::from("/a/one.toml"), PathBuf::from("/b/two.toml")],
            "JJ_CONFIG replaces discovery; the platform paths must not appear"
        );
    }

    #[test]
    fn empty_jj_config_disables_discovery_entirely() {
        let paths = user_config_paths(
            Some(&OsString::from("")),
            Some(Path::new("/home/u/.config")),
            Some(Path::new("/home/u")),
        );
        assert!(paths.is_empty(), "JJ_CONFIG=\"\" must yield zero user layers");
    }

    #[test]
    fn jj_config_drops_empty_path_components() {
        let paths = user_config_paths(Some(&OsString::from(":/a/one.toml::")), None, None);
        assert_eq!(paths, vec![PathBuf::from("/a/one.toml")]);
    }

    #[test]
    fn unset_jj_config_discovers_home_then_platform_file_then_conf_d() {
        let paths = user_config_paths(None, Some(Path::new("/home/u/.config")), Some(Path::new("/home/u")));
        assert_eq!(
            paths,
            vec![
                PathBuf::from("/home/u/.jjconfig.toml"),
                PathBuf::from("/home/u/.config/jj/config.toml"),
                PathBuf::from("/home/u/.config/jj/conf.d"),
            ],
            "ascending precedence: legacy home file, platform file, conf.d"
        );
    }

    /// The CLI's `resolve_user` list (Story 9.28): `~/.jjconfig.toml` only when it exists or no
    /// config dir is known, the platform file always, `conf.d` only when it exists; `JJ_CONFIG`
    /// entries as given. The existing-file expansion follows `load_dir`'s rule.
    #[test]
    fn user_config_candidates_and_edit_candidates_follow_the_cli() {
        let tmp = tempfile::tempdir().unwrap();
        let home = tmp.path().join("home");
        let cfg = tmp.path().join("cfg");
        let env = ConfigEnv {
            config_dir: Some(cfg.clone()),
            home_dir: Some(home.clone()),
            jj_config: None,
            ..bare_env()
        };
        let platform = cfg.join("jj").join("config.toml");
        assert_eq!(super::user_config_candidates(&env), std::slice::from_ref(&platform));
        assert!(super::user_edit_candidates(&env).is_empty());

        std::fs::create_dir_all(cfg.join("jj").join("conf.d").join("sub.toml")).unwrap();
        std::fs::write(cfg.join("jj").join("conf.d").join("b.toml"), "").unwrap();
        std::fs::write(cfg.join("jj").join("conf.d").join("a.toml"), "").unwrap();
        std::fs::create_dir_all(&home).unwrap();
        std::fs::write(home.join(".jjconfig.toml"), "").unwrap();
        let conf_d = cfg.join("jj").join("conf.d");
        assert_eq!(
            super::user_config_candidates(&env),
            [home.join(".jjconfig.toml"), platform, conf_d.clone()]
        );
        assert_eq!(
            super::user_edit_candidates(&env),
            [
                home.join(".jjconfig.toml"),
                conf_d.join("a.toml"),
                conf_d.join("b.toml")
            ],
            "a directory named *.toml is not a file"
        );

        let no_cfg = ConfigEnv {
            config_dir: None,
            home_dir: Some(tmp.path().join("nohome")),
            jj_config: None,
            ..bare_env()
        };
        assert_eq!(
            super::user_config_candidates(&no_cfg),
            [tmp.path().join("nohome").join(".jjconfig.toml")],
            "without a config dir the home file is listed even when absent"
        );
        let pinned = ConfigEnv {
            jj_config: Some(OsString::from("/a.toml:/b")),
            ..bare_env()
        };
        assert_eq!(
            super::user_config_candidates(&pinned),
            [PathBuf::from("/a.toml"), PathBuf::from("/b")]
        );
    }

    #[test]
    fn create_private_dir_all_creates_0700_dirs() {
        use std::os::unix::fs::PermissionsExt as _;
        let tmp = tempfile::tempdir().unwrap();
        let dir = tmp.path().join("a").join("b");
        super::create_private_dir_all(&dir).unwrap();
        for d in [tmp.path().join("a"), dir] {
            assert_eq!(std::fs::metadata(d).unwrap().permissions().mode() & 0o777, 0o700);
        }
    }

    #[test]
    fn unset_jj_config_without_a_config_dir_yields_only_the_home_file() {
        let paths = user_config_paths(None, None, Some(Path::new("/home/u")));
        assert_eq!(paths, vec![PathBuf::from("/home/u/.jjconfig.toml")]);
    }

    #[test]
    fn unset_jj_config_without_home_or_config_dir_yields_nothing() {
        assert!(user_config_paths(None, None, None).is_empty());
    }

    // ── config-id validity ────────────────────────────────────────────────────

    #[test]
    fn config_id_must_be_exactly_twenty_ascii_hex_chars() {
        assert!(is_valid_config_id("0123456789abcdef0123"));
        assert!(!is_valid_config_id("0123456789abcdef012"), "19 chars");
        assert!(!is_valid_config_id("0123456789abcdef01234"), "21 chars");
        assert!(!is_valid_config_id("0123456789abcdef012g"), "non-hex char");
        assert!(
            !is_valid_config_id("0123456789abcdef0123\n"),
            "jj-lib does not trim, so a trailing newline is invalid"
        );
    }

    // ── Secure-config path selection ──────────────────────────────────────────

    #[test]
    fn secure_config_path_without_a_config_dir_skips_the_layer() {
        let tmp = tempfile::tempdir().unwrap();
        let path = secure_config_path(tmp.path(), "config-id", "config.toml", None).unwrap();
        assert_eq!(
            path, None,
            "an unknown <config_dir> skips the secure layer (CLI parity)"
        );
    }

    #[test]
    fn secure_config_path_without_an_id_file_falls_back_to_the_legacy_file() {
        let tmp = tempfile::tempdir().unwrap();
        let path =
            secure_config_path(tmp.path(), "config-id", "config.toml", Some(Path::new("/cfg/jj/repos"))).unwrap();
        assert_eq!(path, Some(tmp.path().join("config.toml")));
    }

    #[test]
    fn secure_config_path_with_a_valid_id_points_into_the_config_dir() {
        let tmp = tempfile::tempdir().unwrap();
        std::fs::write(tmp.path().join("config-id"), "0123456789abcdef0123").unwrap();
        let path =
            secure_config_path(tmp.path(), "config-id", "config.toml", Some(Path::new("/cfg/jj/repos"))).unwrap();
        assert_eq!(
            path,
            Some(PathBuf::from("/cfg/jj/repos/0123456789abcdef0123/config.toml")),
            "the legacy file is neither read nor migrated"
        );
    }

    /// A copied repo's layer sees ANOTHER existing dir recorded; its own dir, a moved (gone)
    /// original and a dir without metadata do not count.
    #[test]
    fn records_another_dir_spots_only_a_copy() {
        let tmp = tempfile::tempdir().unwrap();
        let (original, copy) = (tmp.path().join("a"), tmp.path().join("b"));
        std::fs::create_dir(&original).unwrap();
        std::fs::create_dir(&copy).unwrap();
        let root = tmp.path().join("repos");
        let layer = |dir: &Path| SecureLayer::repo_at(dir.to_owned(), Some(root.clone()));
        let file = layer(&original).create_path(Some(7)).unwrap().expect("created");

        assert!(!layer(&original).records_another_dir(&file), "its own record");
        assert!(
            layer(&copy).records_another_dir(&file),
            "a copy of an existing original"
        );
        assert!(
            !layer(&copy).records_another_dir(&tmp.path().join("nowhere").join("config.toml")),
            "no metadata"
        );
        std::fs::remove_dir_all(&original).unwrap();
        assert!(!layer(&copy).records_another_dir(&file), "a moved original");
    }

    #[test]
    fn secure_config_path_with_a_malformed_id_is_an_error() {
        let tmp = tempfile::tempdir().unwrap();
        std::fs::write(tmp.path().join("config-id"), "not-hex").unwrap();
        let err = secure_config_path(tmp.path(), "config-id", "config.toml", Some(Path::new("/cfg/jj/repos")))
            .expect_err("a malformed config-id must hard-error like the CLI");
        let reason = err.to_string();
        assert!(
            reason.contains("config-id"),
            "the offending path must be named, got: {reason}"
        );
    }

    /// A machine with no determinable `<config_dir>` (no `$HOME`, no absolute
    /// `$XDG_CONFIG_HOME`) gets NO repo/workspace layer at all — the CLI behaves the same
    /// way, because its legacy fallback is only reachable through the migration path that
    /// needs a config dir to migrate INTO.
    #[test]
    fn add_secure_layer_without_a_config_dir_adds_nothing() {
        let tmp = tempfile::tempdir().unwrap();
        std::fs::write(tmp.path().join("config.toml"), "[revsets]\nlog = \"ignored\"\n").unwrap();
        let mut config = StackedConfig::empty();
        add_secure_layer(
            &mut config,
            ConfigSource::Repo,
            tmp.path(),
            "config-id",
            "config.toml",
            None,
        )
        .expect("an unknown <config_dir> is not an error, just no layer");
        assert!(
            config.layers().is_empty(),
            "the legacy file must NOT be read without a <config_dir>"
        );
    }

    /// The `config-id` indirection must actually LOAD the file it points at — composing
    /// the right path is only half of it. Fails if `<root>/<id>/config.toml` is misjoined,
    /// and pins that the legacy file is NOT read once an id file exists.
    #[test]
    fn add_secure_layer_loads_the_file_the_config_id_points_at() {
        let repo_dir = tempfile::tempdir().unwrap();
        let root = tempfile::tempdir().unwrap();
        let id = "0123456789abcdef0123";
        std::fs::write(repo_dir.path().join("config-id"), id).unwrap();
        std::fs::create_dir_all(root.path().join(id)).unwrap();
        std::fs::write(
            root.path().join(id).join("config.toml"),
            "[revsets]\nlog = \"from-config-id\"\n",
        )
        .unwrap();
        // Present on purpose: with a valid id file this must be ignored, not merged.
        std::fs::write(
            repo_dir.path().join("config.toml"),
            "[revsets]\nlog = \"from-legacy\"\n",
        )
        .unwrap();

        let mut config = StackedConfig::empty();
        add_secure_layer(
            &mut config,
            ConfigSource::Repo,
            repo_dir.path(),
            "config-id",
            "config.toml",
            Some(root.path()),
        )
        .expect("the id-addressed file must load");
        assert_eq!(
            config.get::<String>("revsets.log").unwrap(),
            "from-config-id",
            "the legacy file must be neither read nor merged"
        );
    }

    /// End-to-end over [`load_with`]: the repo layer must resolve through
    /// `<config_dir>/jj/repos/<id>/` and the workspace layer through
    /// `<config_dir>/jj/workspaces/<id>/`. Swapping or misspelling either sub-directory
    /// makes BOTH layers miss their file, so neither override survives and this fails.
    #[test]
    fn load_with_reads_repo_and_workspace_layers_through_their_own_config_dirs() {
        let repo_root = tempfile::tempdir().unwrap();
        let cfg = tempfile::tempdir().unwrap();
        let repo_path = repo_root.path().join(".jj").join("repo");
        let jj_dir = repo_root.path().join(".jj");
        std::fs::create_dir_all(&repo_path).unwrap();

        let write_secure = |kind: &str, id: &str, body: &str| {
            let dir = cfg.path().join("jj").join(kind).join(id);
            std::fs::create_dir_all(&dir).unwrap();
            std::fs::write(dir.join("config.toml"), body).unwrap();
        };
        let repo_id = "aaaaaaaaaaaaaaaaaaaa";
        let ws_id = "bbbbbbbbbbbbbbbbbbbb";
        std::fs::write(repo_path.join("config-id"), repo_id).unwrap();
        std::fs::write(jj_dir.join("workspace-config-id"), ws_id).unwrap();
        write_secure(
            "repos",
            repo_id,
            "[revsets]\nlog = \"repo\"\nshort-prefixes = \"repo\"\n",
        );
        write_secure("workspaces", ws_id, "[revsets]\nlog = \"workspace\"\n");

        let env = ConfigEnv {
            config_dir: Some(cfg.path().to_owned()),
            ..bare_env()
        };
        let config =
            load_with(&env, Some(paths(&repo_path, repo_root.path())), NO_COMMAND).expect("the stack must load");

        assert_eq!(
            config.get::<String>("revsets.log").unwrap(),
            "workspace",
            "the workspace layer sits above the repo layer"
        );
        assert_eq!(
            config.get::<String>("revsets.short-prefixes").unwrap(),
            "repo",
            "a key only the repo layer sets still comes through"
        );
    }

    // ── System + environment layers (Story 9.27) ──────────────────────────────

    #[test]
    fn system_config_paths_are_the_clis_and_only_without_jj_config() {
        assert_eq!(
            system_config_paths(Some(Path::new("/etc")), None),
            vec![PathBuf::from("/etc/jj/config.toml"), PathBuf::from("/etc/jj/conf.d")]
        );
        assert!(
            system_config_paths(Some(Path::new("/etc")), Some(&OsString::new())).is_empty(),
            "JJ_CONFIG — even empty — turns the system layer off, as in the CLI"
        );
        assert!(system_config_paths(None, None).is_empty());
    }

    /// System file AND `conf.d` both load, and a user file overrides them — the System layer
    /// sits below User.
    #[test]
    fn load_with_reads_the_system_layer_below_the_user_layer() {
        let sys = tempfile::tempdir().unwrap();
        let home = tempfile::tempdir().unwrap();
        std::fs::create_dir_all(sys.path().join("jj").join("conf.d")).unwrap();
        std::fs::write(sys.path().join("jj").join("config.toml"), "[user]\nname = \"system\"\n").unwrap();
        std::fs::write(
            sys.path().join("jj").join("conf.d").join("a.toml"),
            "[user]\nemail = \"system@example.com\"\n",
        )
        .unwrap();
        std::fs::write(home.path().join(".jjconfig.toml"), "[user]\nname = \"user\"\n").unwrap();

        let env = ConfigEnv {
            jj_config: None,
            home_dir: Some(home.path().to_owned()),
            system_config_dir: Some(sys.path().to_owned()),
            ..bare_env()
        };
        let config = load_with(&env, None, NO_COMMAND).expect("the stack must load");
        assert_eq!(config.get::<String>("user.name").unwrap(), "user", "User beats System");
        assert_eq!(
            config.get::<String>("user.email").unwrap(),
            "system@example.com",
            "conf.d is read like the CLI's load_dir"
        );
    }

    #[test]
    fn a_broken_system_file_is_a_config_error_naming_it() {
        let sys = tempfile::tempdir().unwrap();
        std::fs::create_dir_all(sys.path().join("jj")).unwrap();
        std::fs::write(sys.path().join("jj").join("config.toml"), "not = = toml\n").unwrap();
        let env = ConfigEnv {
            jj_config: None,
            system_config_dir: Some(sys.path().to_owned()),
            ..bare_env()
        };
        let err = load_with(&env, None, NO_COMMAND).expect_err("invalid TOML must refuse");
        assert!(
            matches!(&err, super::ConfigError::Load { hints, .. } if hints[0].ends_with("config.toml")),
            "the hint names the file: {err:?}"
        );
    }

    #[test]
    fn env_base_layer_carries_whoami_no_color_and_visual_over_editor() {
        let env = ConfigEnv {
            hostname: Some("box".to_owned()),
            username: Some("alice".to_owned()),
            ..env_with(&[
                ("NO_COLOR", "1"),
                ("VISUAL", "vis"),
                ("EDITOR", "ed"),
                ("PAGER", "less"),
            ])
        };
        let layer = env_base_layer(&env).expect("the layer builds");
        assert_eq!(layer.source, ConfigSource::EnvBase);
        assert_eq!(layer_str(&layer, "operation.hostname").as_deref(), Some("box"));
        assert_eq!(layer_str(&layer, "operation.username").as_deref(), Some("alice"));
        assert_eq!(layer_str(&layer, "ui.color").as_deref(), Some("never"));
        assert_eq!(layer_str(&layer, "ui.editor").as_deref(), Some("vis"), "VISUAL wins");
        assert_eq!(layer_str(&layer, "ui.pager"), None, "$PAGER is deliberately not read");
    }

    #[test]
    fn env_base_layer_ignores_an_empty_no_color_and_falls_back_to_editor() {
        let layer = env_base_layer(&env_with(&[("NO_COLOR", ""), ("EDITOR", "ed")])).expect("the layer builds");
        assert_eq!(layer_str(&layer, "ui.color"), None);
        assert_eq!(layer_str(&layer, "ui.editor").as_deref(), Some("ed"));
        assert_eq!(layer_str(&layer, "operation.hostname"), None, "no whoami value, no key");
        assert!(env_base_layer(&bare_env()).expect("empty builds").is_empty());
    }

    #[test]
    fn env_overrides_layer_maps_every_jj_variable() {
        let env = env_with(&[
            ("JJ_USER", "Jo"),
            ("JJ_EMAIL", "jo@example.com"),
            ("JJ_TIMESTAMP", "2001-02-03T04:05:06+07:00"),
            ("JJ_RANDOMNESS_SEED", "42"),
            ("JJ_OP_TIMESTAMP", "2001-02-03T04:05:07+07:00"),
            ("JJ_OP_HOSTNAME", "host"),
            ("JJ_OP_USERNAME", "op-user"),
            ("JJ_EDITOR", "jj-ed"),
            ("JJ_PAGER", "jj-pager"),
        ]);
        let layer = env_overrides_layer(&env).expect("the layer builds");
        assert_eq!(layer.source, ConfigSource::EnvOverrides);
        for (name, want) in [
            ("user.name", "Jo"),
            ("user.email", "jo@example.com"),
            ("debug.commit-timestamp", "2001-02-03T04:05:06+07:00"),
            ("debug.operation-timestamp", "2001-02-03T04:05:07+07:00"),
            ("operation.hostname", "host"),
            ("operation.username", "op-user"),
            ("ui.editor", "jj-ed"),
            ("ui.pager", "jj-pager"),
        ] {
            assert_eq!(layer_str(&layer, name).as_deref(), Some(want), "{name}");
        }
        let seed = layer
            .look_up_item("debug.randomness-seed")
            .ok()
            .flatten()
            .and_then(jj_lib::config::ConfigItem::as_integer);
        assert_eq!(seed, Some(42), "the seed is an INTEGER, as the CLI writes it");
    }

    #[test]
    fn an_unparseable_randomness_seed_is_dropped_by_both_readers() {
        let env = env_with(&[("JJ_RANDOMNESS_SEED", "not-a-number")]);
        let layer = env_overrides_layer(&env).expect("the layer builds");
        assert!(layer.is_empty());
        assert_eq!(env.randomness_seed(), None);
        assert_eq!(env_with(&[("JJ_RANDOMNESS_SEED", "7")]).randomness_seed(), Some(7));
    }

    /// The whole precedence chain in one stack: `EnvBase` < User < Repo < `EnvOverrides`, and
    /// the repo layer only exists when a workspace is given.
    #[test]
    fn load_with_orders_env_layers_around_the_file_layers() {
        let repo_root = tempfile::tempdir().unwrap();
        let cfg = tempfile::tempdir().unwrap();
        let user_file = cfg.path().join("user.toml");
        let repo_path = repo_root.path().join(".jj").join("repo");
        std::fs::create_dir_all(&repo_path).unwrap();
        std::fs::write(&user_file, "[operation]\nhostname = \"from-user-file\"\n").unwrap();
        // Legacy repo file (no config-id): read through the `<config_dir>` fallback.
        std::fs::write(
            repo_path.join("config.toml"),
            "[user]\nemail = \"repo@example.com\"\nname = \"Repo\"\n",
        )
        .unwrap();

        let env = ConfigEnv {
            config_dir: Some(cfg.path().to_owned()),
            jj_config: Some(user_file.into_os_string()),
            hostname: Some("from-whoami".to_owned()),
            username: Some("whoami-user".to_owned()),
            ..env_with(&[("JJ_EMAIL", "env@example.com")])
        };
        let with_repo =
            load_with(&env, Some(paths(&repo_path, repo_root.path())), NO_COMMAND).expect("the stack must load");
        assert_eq!(
            with_repo.get::<String>("operation.hostname").unwrap(),
            "from-user-file",
            "User beats EnvBase"
        );
        assert_eq!(with_repo.get::<String>("operation.username").unwrap(), "whoami-user");
        assert_eq!(
            with_repo.get::<String>("user.name").unwrap(),
            "Repo",
            "the repo layer applies"
        );
        assert_eq!(
            with_repo.get::<String>("user.email").unwrap(),
            "env@example.com",
            "EnvOverrides beat the repo layer"
        );

        let without = load_with(&env, None, NO_COMMAND).expect("the start-up stack must load");
        assert_eq!(
            without.get::<String>("user.name").unwrap(),
            "",
            "no workspace, no repo layer"
        );
    }

    #[test]
    fn a_hostnames_scope_matches_the_whoami_hostname() {
        let cfg = tempfile::tempdir().unwrap();
        let user_file = cfg.path().join("user.toml");
        std::fs::write(
            &user_file,
            "[[--scope]]\n--when.hostnames = [\"box\"]\n[--scope.user]\nname = \"scoped\"\n",
        )
        .unwrap();
        let env = |hostname: Option<&str>| ConfigEnv {
            jj_config: Some(user_file.clone().into_os_string()),
            hostname: hostname.map(ToOwned::to_owned),
            ..bare_env()
        };
        let on_box = load_with(&env(Some("box")), None, NO_COMMAND).expect("loads");
        assert_eq!(on_box.get::<String>("user.name").unwrap(), "scoped");
        let unknown = load_with(&env(None), None, NO_COMMAND).expect("loads");
        assert_eq!(
            unknown.get::<String>("user.name").unwrap(),
            "",
            "no hostname resolves as \"\""
        );
    }

    /// Story 9.41: a `--when.commands` scope applies to its command and every subcommand of it
    /// (jj-lib's whole-word prefix), never to another command or to no command at all.
    #[test]
    fn a_commands_scope_matches_its_command_by_whole_word_prefix() {
        use crate::cli_command::{GIT_FETCH, GIT_INIT, LOG};
        let cfg = tempfile::tempdir().unwrap();
        let user_file = cfg.path().join("user.toml");
        std::fs::write(
            &user_file,
            "[[--scope]]\n--when.commands = [\"git f\", \"git fetch\"]\n[--scope.user]\nname = \"scoped\"\n",
        )
        .unwrap();
        let env = ConfigEnv {
            jj_config: Some(user_file.into_os_string()),
            ..bare_env()
        };
        let name = |command| {
            load_with(&env, None, command)
                .expect("loads")
                .get::<String>("user.name")
                .unwrap()
        };
        assert_eq!(name(GIT_FETCH), "scoped");
        assert_eq!(name(Some("git fetch now")), "scoped", "a subcommand matches its prefix");
        assert_eq!(name(GIT_INIT), "", "`git f` is no whole-word prefix of `git init`");
        assert_eq!(name(LOG), "");
        assert_eq!(name(NO_COMMAND), "", "a commands scope never matches no command");
    }

    /// Story 9.41: two resolutions of the same files are the same — the static layers by pointer,
    /// the per-file layers by text — and a scope that flattens for one command only, or any
    /// edited layer, makes them differ.
    #[test]
    fn same_resolution_tells_equal_stacks_from_scoped_and_edited_ones() {
        use super::same_resolution;
        use crate::cli_command::DESCRIBE;
        let cfg = tempfile::tempdir().unwrap();
        let user_file = cfg.path().join("user.toml");
        std::fs::write(
            &user_file,
            "[user]\nname = \"base\"\n[[--scope]]\n--when.commands = [\"describe\"]\n[--scope.user]\nname = \"scoped\"\n",
        )
        .unwrap();
        let env = ConfigEnv {
            jj_config: Some(user_file.into_os_string()),
            ..bare_env()
        };
        let a = load_with(&env, None, NO_COMMAND).expect("loads");
        let b = load_with(&env, None, NO_COMMAND).expect("loads again");
        assert!(same_resolution(&a, &b), "two loads of the same files resolve the same");
        assert!(same_resolution(&a, &a));
        let scoped = load_with(&env, None, DESCRIBE).expect("loads for describe");
        assert!(!same_resolution(&a, &scoped), "the scope adds a layer");

        let mut edited = b.clone();
        edited.add_layer(ConfigLayer::parse(ConfigSource::User, "[user]\nname = \"x\"\n").unwrap());
        let mut other = b;
        other.add_layer(ConfigLayer::parse(ConfigSource::User, "[user]\nname = \"y\"\n").unwrap());
        assert!(!same_resolution(&edited, &other), "same layer count, different text");
    }

    #[test]
    fn a_wrong_typed_identity_refuses_the_settings_naming_the_key() {
        let mut config = StackedConfig::with_defaults();
        config.add_layer(ConfigLayer::parse(ConfigSource::User, "[user]\nname = 1\n").unwrap());
        let err = settings_from(&bare_env(), config).expect_err("a non-string user.name must refuse");
        assert!(err.to_string().contains("user.name"), "got: {err}");

        let settings = settings_from(&bare_env(), StackedConfig::with_defaults()).expect("jj-lib defaults are valid");
        assert_eq!(
            settings.user_name(),
            "",
            "the empty identity is jj-lib's default, not an error"
        );
    }

    /// Only the git backend's own config read is a config fault; every other load failure —
    /// another variant, another backend error — stays an ordinary load failure.
    #[test]
    fn load_config_fault_digs_out_only_the_git_backends_config_read() {
        use jj_lib::backend::BackendLoadError;
        use jj_lib::config::ConfigGetError;
        use jj_lib::store_factories::StoreLoadError;
        use jj_lib::working_copy::WorkingCopyStateError;
        use jj_lib::workspace::WorkspaceLoadError;

        let backend = |inner: Box<dyn std::error::Error + Send + Sync>| {
            WorkspaceLoadError::StoreLoadError(StoreLoadError::Backend(BackendLoadError(inner)))
        };
        let config = ConfigGetError::NotFound {
            name: "git.executable-path".to_owned(),
        };
        let fault = super::load_config_fault(&backend(Box::new(config))).expect("a config fault");
        assert!(fault.to_string().contains("git.executable-path"), "got: {fault}");

        assert!(super::load_config_fault(&backend(Box::new(std::io::Error::other("x")))).is_none());
        assert!(super::load_config_fault(&WorkspaceLoadError::NoWorkspaceHere(PathBuf::from("/x"))).is_none());

        // The working copy keeps its `ConfigGetError` as a `#[source]`: found down the chain.
        let wc = WorkspaceLoadError::WorkingCopyState(WorkingCopyStateError {
            message: "Failed to read the tree state settings".to_owned(),
            err: Box::new(ConfigGetError::NotFound {
                name: "ui.conflict-marker-style".to_owned(),
            }),
        });
        let fault = super::load_config_fault(&wc).expect("a config fault down the chain");
        assert!(fault.to_string().contains("ui.conflict-marker-style"), "got: {fault}");
    }

    /// The reason of a workspace load fault is the CLI's `map_workspace_load_error` text without
    /// its label, one assertion per arm.
    #[test]
    fn load_config_fault_renders_the_clis_load_failure_text() {
        use jj_lib::backend::BackendLoadError;
        use jj_lib::config::ConfigGetError;
        use jj_lib::signing_factory::SignInitError;
        use jj_lib::store_factories::StoreLoadError;
        use jj_lib::working_copy::WorkingCopyStateError;
        use jj_lib::workspace::WorkspaceLoadError;

        let wrong_type = |name: &str| ConfigGetError::Type {
            name: name.to_owned(),
            error: "invalid type: integer `1`".into(),
            source_path: None,
        };
        let reason = |err: &WorkspaceLoadError| {
            let super::ConfigError::Load { reason, .. } = super::load_config_fault(err).expect("a config fault");
            reason
        };

        let git = WorkspaceLoadError::StoreLoadError(StoreLoadError::Backend(BackendLoadError(Box::new(wrong_type(
            "git.executable-path",
        )))));
        assert_eq!(
            reason(&git),
            "The repository appears broken or inaccessible\nCaused by:\n\
             1: Invalid type or value for git.executable-path\n2: invalid type: integer `1`"
        );

        let signing = WorkspaceLoadError::StoreLoadError(StoreLoadError::Signing(SignInitError::BackendConfig(
            wrong_type("signing.backends.ssh.program"),
        )));
        assert_eq!(
            reason(&signing),
            "Failed to configure signing backend\nCaused by:\n\
             1: Invalid type or value for signing.backends.ssh.program\n2: invalid type: integer `1`"
        );

        let wc = WorkspaceLoadError::WorkingCopyState(WorkingCopyStateError {
            message: "Failed to read the tree state settings".to_owned(),
            err: Box::new(wrong_type("ui.conflict-marker-style")),
        });
        assert_eq!(
            reason(&wc),
            "Failed to read the tree state settings\nCaused by:\n\
             1: Invalid type or value for ui.conflict-marker-style\n2: invalid type: integer `1`"
        );
    }

    /// The reason of a workspace creation fault is the CLI's `From<WorkspaceInitError>` text
    /// without its label, one assertion per arm.
    #[test]
    fn init_config_fault_renders_the_clis_creation_failure_text() {
        use jj_lib::backend::BackendInitError;
        use jj_lib::config::ConfigGetError;
        use jj_lib::signing_factory::SignInitError;
        use jj_lib::working_copy::WorkingCopyStateError;
        use jj_lib::workspace::WorkspaceInitError;

        let wrong_type = |name: &str| ConfigGetError::Type {
            name: name.to_owned(),
            error: "invalid type: integer `1`".into(),
            source_path: None,
        };
        let reason = |err: &WorkspaceInitError| {
            let super::ConfigError::Load { reason, .. } = super::init_config_fault(err).expect("a config fault");
            reason
        };

        let git = WorkspaceInitError::Backend(BackendInitError(Box::new(wrong_type("git.executable-path"))));
        assert_eq!(
            reason(&git),
            "Failed to access the repository\nCaused by:\n\
             1: Invalid type or value for git.executable-path\n2: invalid type: integer `1`"
        );

        let wc = WorkspaceInitError::WorkingCopyState(WorkingCopyStateError {
            message: "Failed to read the tree state settings".to_owned(),
            err: Box::new(wrong_type("ui.conflict-marker-style")),
        });
        assert_eq!(
            reason(&wc),
            "Failed to access the repository\nCaused by:\n1: Failed to read the tree state settings\n\
             2: Invalid type or value for ui.conflict-marker-style\n3: invalid type: integer `1`"
        );

        let signing = WorkspaceInitError::SignInit(SignInitError::BackendConfig(wrong_type("signing.backend")));
        assert_eq!(
            reason(&signing),
            "Failed to configure signing backend\nCaused by:\n\
             1: Invalid type or value for signing.backend\n2: invalid type: integer `1`"
        );
    }

    #[test]
    fn init_config_fault_digs_out_the_git_backends_and_the_chains_config_reads() {
        use jj_lib::backend::BackendInitError;
        use jj_lib::config::ConfigGetError;
        use jj_lib::working_copy::WorkingCopyStateError;
        use jj_lib::workspace::WorkspaceInitError;

        let not_found = |name: &str| ConfigGetError::NotFound { name: name.to_owned() };
        let backend =
            |inner: Box<dyn std::error::Error + Send + Sync>| WorkspaceInitError::Backend(BackendInitError(inner));
        let git = backend(Box::new(not_found("git.x")));
        assert!(super::init_config_fault(&git)
            .expect("git fault")
            .to_string()
            .contains("git.x"));
        assert!(super::init_config_fault(&backend(Box::new(std::io::Error::other("x")))).is_none());
        assert!(super::init_config_fault(&WorkspaceInitError::DestinationExists(PathBuf::from("/x"))).is_none());

        let wc = WorkspaceInitError::WorkingCopyState(WorkingCopyStateError {
            message: "Failed to read the tree state settings".to_owned(),
            err: Box::new(not_found("working-copy.exec-bit-change")),
        });
        assert!(super::init_config_fault(&wc)
            .expect("a config fault down the chain")
            .to_string()
            .contains("working-copy.exec-bit-change"));
    }

    /// The CLI's "Check the config file" hint: a wrong-typed value and a TOML parse error from a
    /// file carry it; a missing value, an unreadable file, a fault without a path and every
    /// workspace load/creation fault do not (the CLI reports its own load failure there).
    #[test]
    fn a_config_fault_in_a_known_file_carries_the_cli_check_the_config_file_hint() {
        use jj_lib::backend::{BackendInitError, BackendLoadError};
        use jj_lib::config::{ConfigGetError, ConfigLoadError};
        use jj_lib::store_factories::StoreLoadError;
        use jj_lib::working_copy::WorkingCopyStateError;
        use jj_lib::workspace::{WorkspaceInitError, WorkspaceLoadError};

        let hints = |err: super::ConfigError| {
            let super::ConfigError::Load { hints, .. } = err;
            hints
        };
        let wrong_type = |source_path: Option<&str>| ConfigGetError::Type {
            name: "snapshot.auto-track".to_owned(),
            error: "invalid type".into(),
            source_path: source_path.map(PathBuf::from),
        };
        assert_eq!(
            hints(super::value_error(&wrong_type(Some("/r/config.toml")))),
            ["Check the config file: /r/config.toml"]
        );
        assert!(hints(super::value_error(&wrong_type(None))).is_empty());
        // The reason is the CLI's text: the key, then the cause on a `Caused by:` line.
        let super::ConfigError::Load { reason, .. } = super::value_error(&wrong_type(None));
        assert_eq!(
            reason,
            "Invalid type or value for snapshot.auto-track\nCaused by: invalid type"
        );
        let not_found = ConfigGetError::NotFound { name: "x".to_owned() };
        assert!(hints(super::value_error(&not_found)).is_empty());

        let dir = tempfile::tempdir().expect("tempdir");
        let file = dir.path().join("config.toml");
        std::fs::write(&file, "a = \n").expect("write");
        let parse = StackedConfig::empty()
            .load_file(ConfigSource::Repo, &file)
            .expect_err("not TOML");
        let parse_fault = super::file_error(&parse);
        let super::ConfigError::Load { reason, fault, .. } = &parse_fault;
        assert!(
            reason.starts_with("Configuration cannot be parsed as TOML document\nCaused by: TOML parse error"),
            "the CLI's text, no path: {reason}"
        );
        assert_eq!(fault.as_ref().and_then(|fault| fault.path.as_ref()), Some(&file));
        assert_eq!(
            hints(parse_fault),
            [format!("Check the config file: {}", file.display())]
        );
        let read = ConfigLoadError::Read(jj_lib::file_util::PathError {
            path: file.clone(),
            source: std::io::Error::other("x"),
        });
        let read_fault = super::file_error(&read);
        let super::ConfigError::Load { reason, fault, .. } = &read_fault;
        assert_eq!(
            reason,
            &format!(
                "Failed to read configuration file\nCaused by:\n1: Cannot access {}\n2: x",
                file.display()
            )
        );
        assert_eq!(fault, &None, "what cannot be read is not known to be broken");
        assert!(hints(read_fault).is_empty());

        let load = WorkspaceLoadError::StoreLoadError(StoreLoadError::Backend(BackendLoadError(Box::new(wrong_type(
            Some("/r/config.toml"),
        )))));
        assert!(hints(super::load_config_fault(&load).expect("git fault")).is_empty());
        let chain = WorkspaceLoadError::WorkingCopyState(WorkingCopyStateError {
            message: "Failed to read the tree state settings".to_owned(),
            err: Box::new(wrong_type(Some("/r/config.toml"))),
        });
        assert!(hints(super::load_config_fault(&chain).expect("chain fault")).is_empty());
        let init = WorkspaceInitError::Backend(BackendInitError(Box::new(wrong_type(Some("/r/config.toml")))));
        assert!(hints(super::init_config_fault(&init).expect("init fault")).is_empty());
    }

    #[test]
    fn user_email_reads_the_stack_and_refuses_a_wrong_type() {
        assert_eq!(user_email(&StackedConfig::with_defaults()).unwrap(), "");
        let mut config = StackedConfig::with_defaults();
        config.add_layer(ConfigLayer::parse(ConfigSource::User, "[user]\nemail = 1\n").unwrap());
        let err = user_email(&config).expect_err("a non-string user.email must refuse");
        assert!(err.to_string().contains("user.email"), "got: {err}");
    }

    // ── Stack fingerprint ─────────────────────────────────────────────────────

    #[test]
    fn stamp_records_absence_and_presence() {
        let tmp = tempfile::tempdir().unwrap();
        let path = tmp.path().join("f.toml");
        assert_eq!(stamp(&path).meta, None);
        std::fs::write(&path, "x").unwrap();
        assert_eq!(stamp(&path).meta.map(|(_, len)| len), Some(1));
    }

    /// Every input the fingerprint is documented to cover changes it: a system `conf.d`
    /// entry edited in place, a user file, the resolved repo file, the id file, the
    /// environment and the `whoami` values. An untouched stack fingerprints equal.
    #[test]
    fn the_fingerprint_changes_with_every_input_of_the_stack() {
        let sys = tempfile::tempdir().unwrap();
        let cfg = tempfile::tempdir().unwrap();
        let repo_root = tempfile::tempdir().unwrap();
        let repo_path = repo_root.path().join(".jj").join("repo");
        std::fs::create_dir_all(&repo_path).unwrap();
        let conf_d = sys.path().join("jj").join("conf.d");
        std::fs::create_dir_all(&conf_d).unwrap();
        std::fs::write(conf_d.join("a.toml"), "").unwrap();
        std::fs::write(conf_d.join("ignored.txt"), "").unwrap();

        let env = ConfigEnv {
            config_dir: Some(cfg.path().to_owned()),
            jj_config: None,
            system_config_dir: Some(sys.path().to_owned()),
            ..bare_env()
        };
        let ws = paths(&repo_path, repo_root.path());
        let base = fingerprint_with(&env, ws).expect("fingerprints");
        assert_eq!(
            base,
            fingerprint_with(&env, ws).expect("fingerprints"),
            "stable when nothing changed"
        );

        let changed = |edit: &dyn Fn()| {
            let before = fingerprint_with(&env, ws).expect("fingerprints");
            edit();
            assert_ne!(before, fingerprint_with(&env, ws).expect("fingerprints"));
        };
        changed(&|| std::fs::write(conf_d.join("a.toml"), "[user]\nname = \"x\"\n").unwrap());
        changed(&|| std::fs::write(conf_d.join("b.toml"), "").unwrap());
        changed(&|| {
            std::fs::create_dir_all(cfg.path().join("jj")).unwrap();
            std::fs::write(cfg.path().join("jj").join("config.toml"), "").unwrap();
        });
        changed(&|| std::fs::write(repo_path.join("config.toml"), "").unwrap());
        changed(&|| std::fs::write(repo_path.join("config-id"), "0123456789abcdef0123").unwrap());

        assert_ne!(base, fingerprint_with(&env_with(&[("JJ_USER", "x")]), ws).unwrap());
        let whoami = ConfigEnv {
            hostname: Some("h".to_owned()),
            ..bare_env()
        };
        assert_ne!(
            fingerprint_with(&bare_env(), ws).unwrap(),
            fingerprint_with(&whoami, ws).unwrap()
        );
    }

    #[test]
    fn a_malformed_config_id_fails_the_fingerprint_like_the_stack() {
        let cfg = tempfile::tempdir().unwrap();
        let repo_root = tempfile::tempdir().unwrap();
        let repo_path = repo_root.path().join(".jj").join("repo");
        std::fs::create_dir_all(&repo_path).unwrap();
        std::fs::write(repo_path.join("config-id"), "nope").unwrap();
        let env = ConfigEnv {
            config_dir: Some(cfg.path().to_owned()),
            ..bare_env()
        };
        let err = fingerprint_with(&env, paths(&repo_path, repo_root.path())).expect_err("must refuse");
        assert!(err.to_string().contains("config-id"), "got: {err}");
    }

    // ── Repo-config writers (Epic 9 follow-up J) ──────────────────────────────
    //
    // Unit-tested directly against tempfile paths: every row here is about the FILE, and a
    // real workspace would add nothing but cost. The rows that need a repo (the transaction
    // ordering, the same-session read-back) live in `tests/it/git_remotes.rs`.

    /// Writes `body` to a fresh temp dir and returns `(dir, path)`.
    fn repo_config(body: &str) -> (tempfile::TempDir, PathBuf) {
        let tmp = tempfile::tempdir().unwrap();
        let path = tmp.path().join("config.toml");
        std::fs::write(&path, body).unwrap();
        (tmp, path)
    }

    fn read_back(path: &Path) -> String {
        std::fs::read_to_string(path).expect("the config file must still be readable")
    }

    /// Loads `path` exactly as the two verbs do, so every writer row below exercises the
    /// real load-then-write pairing rather than a shortcut the production path never takes.
    fn load(path: &Path) -> Option<ConfigFile> {
        load_repo_config_file(Some(path)).expect("the repo config must load")
    }

    const PINNED: &str = "\
[remotes.origin]
fetch-bookmarks = \"main\"

[revset-aliases]
'trunk()' = 'main@origin'
";

    #[test]
    fn remove_drops_the_remotes_section_and_the_matching_trunk_alias() {
        let (_tmp, path) = repo_config(PINNED);
        remove_remote_from_repo_config(load(&path), "origin").expect("the rewrite must succeed");
        let after = read_back(&path);
        assert!(!after.contains("remotes.origin"), "the section must be gone: {after:?}");
        assert!(
            !after.contains("trunk()"),
            "the alias must be DELETED so the repo layer stops defining it: {after:?}"
        );
    }

    #[test]
    fn rename_moves_the_remotes_section_and_repoints_the_trunk_alias() {
        let (_tmp, path) = repo_config(PINNED);
        rename_remote_in_repo_config(load(&path), "origin", "upstream").expect("the rewrite must succeed");
        let after = read_back(&path);
        assert!(
            after.contains("[remotes.upstream]"),
            "the SECTION itself must move — a re-pointed alias alone is not enough: {after:?}"
        );
        assert!(
            !after.contains("remotes.origin"),
            "…and the old name must be gone: {after:?}"
        );
        assert!(
            after.contains("fetch-bookmarks = \"main\""),
            "the section's VALUE must survive the move: {after:?}"
        );
        // Pinned exactly, not `contains(a) || contains(b)`: `set_value` re-emits the value,
        // so the resulting spelling is a fact about the writer worth freezing.
        assert!(
            after.contains("'trunk()' = \"main@upstream\"\n"),
            "the alias must keep its bookmark and name the new remote: {after:?}"
        );
    }

    /// Both edits key on the REMOTE name alone, so a remote of another name is untouched —
    /// and so is an alias that names one.
    #[test]
    fn an_alias_and_a_section_naming_a_different_remote_survive_both_verbs() {
        let body = "[remotes.other]\nfetch-tags = \"none\"\n\n[revset-aliases]\n'trunk()' = 'main@other'\n";
        let (_tmp, remove_path) = repo_config(body);
        remove_remote_from_repo_config(load(&remove_path), "origin").expect("remove");
        assert!(read_back(&remove_path).contains("main@other"));
        assert!(read_back(&remove_path).contains("remotes.other"));

        let (_tmp2, rename_path) = repo_config(body);
        rename_remote_in_repo_config(load(&rename_path), "origin", "upstream").expect("rename");
        assert!(read_back(&rename_path).contains("main@other"));
        assert!(read_back(&rename_path).contains("remotes.other"));
    }

    /// Anything that is not a PLAIN remote symbol is left exactly as the user wrote it — a
    /// compound expression, an unparseable one, and a non-string value alike.
    #[test]
    fn a_trunk_alias_that_is_not_a_plain_remote_symbol_survives_both_verbs() {
        for value in ["'latest(main@origin)'", "'('", "42"] {
            let body = format!("[revset-aliases]\n'trunk()' = {value}\n");
            let (_tmp, path) = repo_config(&body);
            remove_remote_from_repo_config(load(&path), "origin").expect("remove");
            assert_eq!(read_back(&path), body, "remove must leave {value} alone");

            let (_tmp2, path2) = repo_config(&body);
            rename_remote_in_repo_config(load(&path2), "origin", "upstream").expect("rename");
            assert_eq!(read_back(&path2), body, "rename must leave {value} alone");
        }
    }

    /// A `revset-aliases` that is not a table at all: `look_up_item` reports the middle node,
    /// which is treated exactly like an absent alias.
    #[test]
    fn a_non_table_revset_aliases_key_is_left_alone() {
        let body = "revset-aliases = 42\n";
        let (_tmp, path) = repo_config(body);
        remove_remote_from_repo_config(load(&path), "origin").expect("remove");
        assert_eq!(read_back(&path), body);
    }

    /// `None` is the state the CLI's `existing_repo_config_file` returns when no repo layer
    /// was loaded: both writers succeed and, having no file at all, touch nothing. The
    /// loader must produce that `None` for a path that does not exist — and must NOT create
    /// the file by loading an empty document into it, which is what the unconditional
    /// `save()` would otherwise do. That [`existing_repo_config_file`] resolves such a path
    /// for a real workspace with no repo-level file is pinned by
    /// `tests/it/git_remotes.rs::without_a_repo_config_file_both_verbs_succeed_and_create_none`.
    #[test]
    fn an_absent_repo_config_is_a_no_op_for_both_writers() {
        let tmp = tempfile::tempdir().unwrap();
        let missing = tmp.path().join("config.toml");

        remove_remote_from_repo_config(load(&missing), "origin").expect("remove must succeed");
        rename_remote_in_repo_config(load(&missing), "origin", "upstream").expect("rename must succeed");
        assert!(!missing.exists(), "neither writer may bring the file into being");

        // The `path == None` arm (no `<config_dir>` at all) is the same no-op.
        assert!(load_repo_config_file(None).expect("no path is not an error").is_none());
        remove_remote_from_repo_config(None, "origin").expect("remove must succeed");
        rename_remote_in_repo_config(None, "origin", "upstream").expect("rename must succeed");
    }

    /// `toml_edit` round-trips the document, so everything the two edits do not touch —
    /// comments, key order, quoting, blank lines, unrelated tables — survives byte-for-byte.
    ///
    /// Asserted as the WHOLE expected file, not as fragments: re-indentation, a collapsed
    /// blank line or a reordered key would leave every `contains` row green while changing
    /// the file the user has to keep reading.
    #[test]
    fn comments_and_unrelated_keys_survive_the_rewrite() {
        let body = "\
# a comment the user wrote
[revsets]
log = \"mine\"   # trailing comment

[remotes.origin]
fetch-bookmarks = \"main\"

[remotes.keepme]
fetch-tags = \"none\"

[revset-aliases]
'trunk()' = 'main@origin'
'wip()' = 'description(\"wip\")'
";
        let (_tmp, path) = repo_config(body);
        remove_remote_from_repo_config(load(&path), "origin").expect("remove");
        assert_eq!(
            read_back(&path),
            "\
# a comment the user wrote
[revsets]
log = \"mine\"   # trailing comment

[remotes.keepme]
fetch-tags = \"none\"

[revset-aliases]
'wip()' = 'description(\"wip\")'
",
            "only the two edits may change the file"
        );
    }

    #[test]
    fn an_absent_or_non_table_remotes_key_is_not_an_error() {
        for body in ["[revsets]\nlog = \"mine\"\n", "remotes = 42\n"] {
            let (_tmp, path) = repo_config(body);
            remove_remote_from_repo_config(load(&path), "origin").expect("remove");
            assert_eq!(read_back(&path), body);

            let (_tmp2, path2) = repo_config(body);
            rename_remote_in_repo_config(load(&path2), "origin", "upstream").expect("rename");
            assert_eq!(read_back(&path2), body);
        }
    }

    /// `as_table_like_mut`, not `as_table_mut`: the inline spelling is edited too, exactly
    /// as the CLI does.
    #[test]
    fn an_inline_remotes_table_is_edited_too() {
        let (_tmp, path) = repo_config("remotes = { origin = { fetch-tags = \"none\" } }\n");
        rename_remote_in_repo_config(load(&path), "origin", "upstream").expect("rename");
        let after = read_back(&path);
        assert!(after.contains("upstream"), "the inline entry must move: {after:?}");
        assert!(!after.contains("origin"), "…and the old key must be gone: {after:?}");
    }

    /// Invalid TOML is refused by the LOADER, which the verbs run before they open a
    /// transaction — so this refusal costs no mutation at all.
    #[test]
    fn an_unparseable_repo_config_is_a_config_error_naming_the_file() {
        let (_tmp, path) = repo_config("not = = toml\n");
        let err = load_repo_config_file(Some(&path)).expect_err("invalid TOML must refuse");
        assert!(
            matches!(&err, super::ConfigError::Load { reason, hints, .. }
                if reason.contains("TOML parse error") && hints[0].ends_with("config.toml")),
            "the parse position and (in the hint) the file must both be named, got: {err:?}"
        );
    }

    /// The other half: an unwritable file LOADS fine, so only `save()` fails — the one
    /// failure the verbs cannot raise before mutating.
    #[test]
    fn an_unwritable_repo_config_is_a_config_error() {
        use std::os::unix::fs::PermissionsExt as _;

        let (_tmp, path) = repo_config(PINNED);
        let file = load(&path);
        // Set AFTER the load, so the load succeeds and only `save()` can fail. The DIRECTORY:
        // jj-lib 0.47 saves through a temp file next to it, replacing even a read-only file.
        let dir = path.parent().unwrap();
        std::fs::set_permissions(dir, std::fs::Permissions::from_mode(0o555)).unwrap();
        let err = rename_remote_in_repo_config(file, "origin", "upstream").expect_err("an unwritable file must refuse");
        let reason = err.to_string();
        std::fs::set_permissions(dir, std::fs::Permissions::from_mode(0o755)).unwrap();
        assert!(
            reason.contains("config.toml"),
            "the io reason must name the file, got: {reason}"
        );
    }

    // ── The create-mode resolver + the trunk writer (Epic 9 follow-up K) ──────
    //
    // Pinned exactly, header included: `ConfigFile::load_or_empty` stamps a fresh document
    // with jj-lib's own schema line and re-emits the alias KEY double-quoted. Both are
    // jj-lib's spelling, so a `jj git init`-created file looks the same — freezing the whole
    // string is what would catch us hand-rolling the file instead.
    //
    // Unit rows only: every assertion here is about the FILE and the `config-id` indirection,
    // which plain temp dirs reproduce exactly. The rows that need a real conversion (which
    // remote wins, what `trunk()` then evaluates to, a failed alias write) live in
    // `tests/it/convert.rs` and `tests/it/convert_alias_write_failure.rs`.

    /// What `ConfigFile::load_or_empty` puts at the top of a file it had to invent.
    const FRESH_FILE_HEADER: &str = "#:schema https://docs.jj-vcs.dev/latest/config-schema.json\n\n";

    #[test]
    fn create_without_a_config_dir_writes_nothing_and_the_writer_is_a_no_op() {
        let repo_dir = tempfile::tempdir().unwrap();
        let file =
            create_repo_config_file(repo_dir.path(), None, None).expect("an unknown <config_dir> is not an error");
        assert!(file.is_none(), "no <config_dir> means no file to write");
        set_trunk_alias(file, "main@origin").expect("the writer must succeed with nothing to write");
        assert!(
            !repo_dir.path().join("config-id").exists(),
            "the skip must be total — not even a config-id may be generated"
        );
    }

    /// The whole create path in one row: a fresh `config-id` in the repo dir, the file under
    /// `<root>/<id>/config.toml`, and the alias line the CLI's `write_repo_presets` emits.
    #[test]
    fn create_then_set_trunk_alias_writes_the_alias_under_the_generated_config_id() {
        let repo_dir = tempfile::tempdir().unwrap();
        let root = tempfile::tempdir().unwrap();

        let file = create_repo_config_file(repo_dir.path(), Some(root.path()), None).expect("the create must succeed");
        let path = file.as_ref().expect("a config file must be created").path().to_owned();

        let id = std::fs::read_to_string(repo_dir.path().join("config-id")).expect("config-id must be written");
        assert!(
            is_valid_config_id(&id),
            "the generated id must satisfy jj-lib's own validity rule, got: {id:?}"
        );
        assert_eq!(
            path,
            root.path().join(&id).join("config.toml"),
            "the file must land where `secure_config_path` will later look for it"
        );

        set_trunk_alias(file, "main@origin").expect("the alias write must succeed");
        assert_eq!(
            read_back(&path),
            format!("{FRESH_FILE_HEADER}[revset-aliases]\n\"trunk()\" = \"main@origin\"\n"),
            "the alias must be the file's only content"
        );
    }

    /// `JJ_RANDOMNESS_SEED` makes the generated `config-id` deterministic, as it does in the
    /// CLI: two repos created with the same seed get the same id.
    #[test]
    fn a_randomness_seed_makes_the_config_id_deterministic() {
        let ids: Vec<String> = (0..2)
            .map(|_| {
                let repo_dir = tempfile::tempdir().unwrap();
                let root = tempfile::tempdir().unwrap();
                create_repo_config_file(repo_dir.path(), Some(root.path()), Some(42)).expect("the create must succeed");
                std::fs::read_to_string(repo_dir.path().join("config-id")).expect("config-id")
            })
            .collect();
        assert!(is_valid_config_id(&ids[0]));
        assert_eq!(ids[0], ids[1]);
    }

    /// A second call re-uses the id the first one wrote and EDITS the existing file rather
    /// than replacing it — the same `load_or_empty` guarantee the CLI relies on.
    #[test]
    fn create_reuses_an_existing_config_id_and_preserves_the_file() {
        let repo_dir = tempfile::tempdir().unwrap();
        let root = tempfile::tempdir().unwrap();
        let first = create_repo_config_file(repo_dir.path(), Some(root.path()), None).expect("first create");
        let path = first.as_ref().expect("file").path().to_owned();
        set_trunk_alias(first, "main@origin").expect("first write");
        let id = std::fs::read_to_string(repo_dir.path().join("config-id")).expect("config-id");

        let second = create_repo_config_file(repo_dir.path(), Some(root.path()), None).expect("second create");
        assert_eq!(second.as_ref().expect("file").path(), path, "the id must be re-used");
        set_trunk_alias(second, "master@upstream").expect("second write");

        assert_eq!(
            std::fs::read_to_string(repo_dir.path().join("config-id")).unwrap(),
            id,
            "a second create must not mint a new id"
        );
        assert_eq!(
            read_back(&path),
            format!("{FRESH_FILE_HEADER}[revset-aliases]\n\"trunk()\" = \"master@upstream\"\n")
        );
    }

    #[test]
    fn a_secure_config_root_that_cannot_be_created_is_a_config_error() {
        let repo_dir = tempfile::tempdir().unwrap();
        let tmp = tempfile::tempdir().unwrap();
        let blocker = tmp.path().join("not-a-dir");
        std::fs::write(&blocker, "regular file").unwrap();

        let err = create_repo_config_file(repo_dir.path(), Some(&blocker.join("repos")), None)
            .expect_err("an uncreatable secure-config root must refuse");
        let super::ConfigError::Load { reason, .. } = &err;
        assert!(
            reason.starts_with("Failed to determine the secure config for a repo\nCaused by:\n1: Cannot access "),
            "the CLI's text: {reason}"
        );
        assert!(
            reason.contains("repos"),
            "the offending path must be named, got: {reason}"
        );
        assert!(
            !repo_dir.path().join("config-id").exists(),
            "a failed create must not leave a config-id pointing at nothing"
        );
    }

    /// The other half: the directory is fine but the file already there is not TOML — the
    /// `load_or_empty` step refuses, exactly as it does on the read side.
    #[test]
    fn an_unparseable_existing_repo_config_refuses_the_create() {
        let repo_dir = tempfile::tempdir().unwrap();
        let root = tempfile::tempdir().unwrap();
        let id = "0123456789abcdef0123";
        std::fs::write(repo_dir.path().join("config-id"), id).unwrap();
        std::fs::create_dir_all(root.path().join(id)).unwrap();
        std::fs::write(root.path().join(id).join("config.toml"), "not = = toml\n").unwrap();

        let err = create_repo_config_file(repo_dir.path(), Some(root.path()), None)
            .expect_err("invalid TOML must refuse before anything is written");
        assert!(
            matches!(&err, super::ConfigError::Load { reason, hints, .. }
                if reason.contains("TOML parse error") && hints[0].ends_with("config.toml")),
            "the parse position and (in the hint) the file must both be named, got: {err:?}"
        );
    }

    /// The alias is SET, not appended: a repo config that already defines `trunk()` ends up
    /// with the new symbol and keeps everything else byte-for-byte.
    #[test]
    fn set_trunk_alias_overwrites_an_existing_alias_and_leaves_the_rest_alone() {
        let (_tmp, path) = repo_config(PINNED);
        set_trunk_alias(load(&path), "master@upstream").expect("the alias write must succeed");
        assert_eq!(
            read_back(&path),
            "\
[remotes.origin]
fetch-bookmarks = \"main\"

[revset-aliases]
'trunk()' = \"master@upstream\"
",
            "only the alias value may change"
        );
    }

    /// A preset under a `remotes.<name>` that is not a table cannot be set (jj-lib's
    /// `WouldOverwriteValue`): the writer refuses naming the node, without a panic (the CLI's
    /// `.expect` would panic) and without saving. The remote writer never sets below
    /// `remotes.<name>`, so the same file renames fine.
    #[test]
    fn a_preset_below_a_non_table_remote_refuses_while_the_rename_writer_succeeds() {
        const NON_TABLE: &str = "[remotes]\norigin = \"x\"\n\n[revset-aliases]\n'trunk()' = \"main@origin\"\n";
        let (_tmp, path) = repo_config(NON_TABLE);
        let tags = ["v*".to_owned()];
        let presets = RepoPresets {
            remote: "origin",
            fetch_bookmarks: None,
            fetch_tags: Some(&tags),
            trunk: None,
        };
        let super::ConfigError::Load { reason, .. } =
            write_repo_presets(|| Ok(load(&path)), presets).expect_err("the parent is not a table");
        assert!(reason.contains("remotes.origin"), "{reason}");
        assert_eq!(read_back(&path), NON_TABLE, "nothing is saved");

        rename_remote_in_repo_config(load(&path), "origin", "upstream").expect("the rename succeeds");
        let text = read_back(&path);
        assert!(
            text.contains("upstream = \"x\"")
                && text.contains("'trunk()' = \"main@upstream\"")
                && !text.contains("origin"),
            "{text}"
        );
    }

    #[test]
    fn an_unwritable_file_makes_the_trunk_writer_refuse() {
        use std::os::unix::fs::PermissionsExt as _;

        let (_tmp, path) = repo_config(PINNED);
        let file = load(&path);
        // Set AFTER the load, so the load succeeds and only `save()` can fail. The DIRECTORY:
        // jj-lib 0.47 saves through a temp file next to it, replacing even a read-only file.
        let dir = path.parent().unwrap();
        std::fs::set_permissions(dir, std::fs::Permissions::from_mode(0o555)).unwrap();
        let err = set_trunk_alias(file, "main@origin").expect_err("an unwritable file must refuse");
        let reason = err.to_string();
        std::fs::set_permissions(dir, std::fs::Permissions::from_mode(0o755)).unwrap();
        assert!(
            reason.contains("config.toml"),
            "the io reason must name the file, got: {reason}"
        );
    }

    #[test]
    fn secure_config_path_propagates_an_unreadable_id_file() {
        let tmp = tempfile::tempdir().unwrap();
        // A DIRECTORY named `config-id`: read_to_string fails with something other than
        // NotFound, which must propagate rather than silently fall back to the legacy file.
        std::fs::create_dir(tmp.path().join("config-id")).unwrap();
        let err = secure_config_path(tmp.path(), "config-id", "config.toml", Some(Path::new("/cfg/jj/repos")))
            .expect_err("an unreadable config-id must propagate");
        assert!(err.to_string().contains("config-id"));
    }

    /// The remote writers' own refusal of a malformed `config-id`. Through [`crate::Repo`] the
    /// pre-verb snapshot (Story 9.26) reads the same stack first and refuses before them, so the
    /// function is called directly.
    #[test]
    fn existing_repo_config_file_refuses_a_malformed_config_id() {
        test_helpers::pin_test_env();
        let tmp = tempfile::tempdir().unwrap();
        let repo = crate::Repo::init(&crate::InitOptions {
            path: std::path::PathBuf::from(tmp.path()),
            ..Default::default()
        })
        .result
        .expect("init");
        std::fs::write(repo.workspace().repo_path().join("config-id"), "not-hex").unwrap();
        let err = super::existing_repo_config_file(repo.workspace()).expect_err("a malformed config-id must refuse");
        assert!(err.to_string().contains("config-id"), "{err}");
    }

    /// Every key `GitSettings::from_settings` reads is type-checked by the import options, like
    /// the CLI's; unset, each falls back to jj-lib's own default and reads fine.
    #[test]
    fn git_import_options_type_check_every_git_settings_key() {
        let defaults = git_import_options(&load_with(&bare_env(), None, NO_COMMAND).expect("the bare stack loads"))
            .expect("jj-lib's defaults read");
        assert!(defaults.abandon_unreachable_commits);
        for (toml, key) in [
            ("git.executable-path = 1\n", "git.executable-path"),
            ("git.write-change-id-header = \"yes\"\n", "git.write-change-id-header"),
        ] {
            let err = git_import_options(&stack_with(toml)).expect_err("a wrong-typed key refuses");
            assert!(err.to_string().contains(key), "{key}: {err}");
        }
    }

    // ── The start-up secure-config fix-up (Story 9.37) ──────────────────────────
    //
    // The mechanism over explicit environments — no process env: order, refusals, the no-config-dir
    // skip and the state-based kinds. The public-API rows live in `tests/it/secure_config_fixups.rs`.

    /// A workspace at `<tmp>/<name>` whose `.jj/repo` holds `repo_body` as the LEGACY repo config
    /// (and `.jj` `ws_body` as the legacy workspace config, when given); the env's `<config_dir>` is
    /// `<tmp>/cfg`. Returns `(env, repo dir, workspace root)`.
    fn legacy_workspace(
        tmp: &Path,
        name: &str,
        repo_body: &str,
        ws_body: Option<&str>,
    ) -> (ConfigEnv, PathBuf, PathBuf) {
        let root = tmp.join(name);
        let repo = root.join(".jj").join("repo");
        std::fs::create_dir_all(&repo).unwrap();
        std::fs::write(repo.join("config.toml"), repo_body).unwrap();
        if let Some(body) = ws_body {
            std::fs::write(root.join(".jj").join("workspace-config.toml"), body).unwrap();
        }
        let env = ConfigEnv {
            config_dir: Some(tmp.join("cfg")),
            ..bare_env()
        };
        (env, repo, root)
    }

    fn kinds(warnings: &[crate::Warning]) -> Vec<crate::WarningKind> {
        warnings.iter().map(|w| w.kind).collect()
    }

    /// Both legacy files migrate, repo FIRST: each gets its own id and secure file, keeps its
    /// bytes, and the legacy path becomes a symlink to the new file.
    #[test]
    fn the_fix_up_migrates_the_repo_then_the_workspace_layer() {
        let tmp = tempfile::tempdir().unwrap();
        let (env, repo, root) = legacy_workspace(tmp.path(), "ws", "[a]\nb = 1\n", Some("[c]\nd = 2\n"));
        let mut sink = Vec::new();
        fix_up_secure_config(&env, paths(&repo, &root), &mut sink).expect("the fix-up runs");

        assert_eq!(
            kinds(&sink),
            [crate::WarningKind::ConfigMigrated, crate::WarningKind::ConfigMigrated]
        );
        let repo_id = std::fs::read_to_string(repo.join("config-id")).expect("repo id");
        let ws_id = std::fs::read_to_string(root.join(".jj").join("workspace-config-id")).expect("ws id");
        let repo_file = tmp.path().join("cfg/jj/repos").join(&repo_id).join("config.toml");
        let ws_file = tmp.path().join("cfg/jj/workspaces").join(&ws_id).join("config.toml");
        assert_eq!(std::fs::read_to_string(&repo_file).unwrap(), "[a]\nb = 1\n");
        assert_eq!(std::fs::read_to_string(&ws_file).unwrap(), "[c]\nd = 2\n");
        assert_eq!(
            sink[0].message,
            format!(
                "Your config file has been migrated from {} to {}. You can edit the new file with `jj config edit`",
                repo.join("config.toml").display(),
                repo_file.display()
            )
        );
        assert!(sink[1].message.contains("workspace-config.toml"), "{}", sink[1].message);
        assert_eq!(std::fs::read_link(repo.join("config.toml")).unwrap(), repo_file);

        let mut again = Vec::new();
        fix_up_secure_config(&env, paths(&repo, &root), &mut again).expect("a second pass runs");
        assert!(again.is_empty(), "nothing left to fix: {again:?}");
    }

    /// The system and user layers load FIRST: a broken user file refuses before any fix-up.
    #[test]
    fn a_broken_user_file_refuses_before_any_fix_up() {
        let tmp = tempfile::tempdir().unwrap();
        let (env, repo, root) = legacy_workspace(tmp.path(), "ws", "[a]\nb = 1\n", None);
        let user = tmp.path().join("user.toml");
        std::fs::write(&user, "not toml [").unwrap();
        let env = ConfigEnv {
            jj_config: Some(user.into_os_string()),
            ..env
        };
        let mut sink = Vec::new();
        let err = fix_up_secure_config(&env, paths(&repo, &root), &mut sink).expect_err("the user file refuses");
        assert!(
            matches!(&err, super::ConfigError::Load { hints, .. } if hints[0].ends_with("user.toml")),
            "{err:?}"
        );
        assert!(sink.is_empty());
        assert!(!repo.join("config-id").exists(), "nothing was migrated");
        assert!(std::fs::symlink_metadata(repo.join("config.toml")).unwrap().is_file());
    }

    /// A broken repo file refuses AFTER the repo fix-up (which already migrated it) and BEFORE the
    /// workspace's; the migration's warning stays in the sink.
    #[test]
    fn a_broken_repo_file_refuses_after_its_fix_up_and_before_the_workspace_one() {
        let tmp = tempfile::tempdir().unwrap();
        let (env, repo, root) = legacy_workspace(tmp.path(), "ws", "not toml [", Some("[c]\nd = 2\n"));
        let mut sink = Vec::new();
        let err = fix_up_secure_config(&env, paths(&repo, &root), &mut sink).expect_err("the repo file refuses");
        assert!(
            matches!(&err, super::ConfigError::Load { hints, .. } if hints[0].contains("cfg/jj/repos")),
            "the NEW file is named: {err:?}"
        );
        assert_eq!(kinds(&sink), [crate::WarningKind::ConfigMigrated]);
        assert!(repo.join("config-id").exists());
        assert!(
            !root.join(".jj").join("workspace-config-id").exists(),
            "the workspace was not reached"
        );
    }

    /// A malformed id file keeps the read side's path-named refusal, and nothing is written.
    #[test]
    fn a_malformed_id_refuses_naming_the_id_file_and_writes_nothing() {
        let tmp = tempfile::tempdir().unwrap();
        let (env, repo, root) = legacy_workspace(tmp.path(), "ws", "", None);
        std::fs::write(repo.join("config-id"), "xyz").unwrap();
        let mut sink = Vec::new();
        let err = fix_up_layers(&env, paths(&repo, &root), &mut sink).expect_err("a malformed id refuses");
        let reason = err.to_string();
        assert!(
            reason.contains("config-id") && reason.contains("invalid config ID"),
            "{reason}"
        );
        assert!(sink.is_empty());
        assert!(!tmp.path().join("cfg").exists(), "nothing created under <config_dir>");
    }

    /// No `<config_dir>` known: nothing runs, as the CLI's `load_secure_config` returns `None`.
    #[test]
    fn without_a_config_dir_nothing_is_fixed_up() {
        let tmp = tempfile::tempdir().unwrap();
        let (env, repo, root) = legacy_workspace(tmp.path(), "ws", "[a]\nb = 1\n", Some(""));
        let env = ConfigEnv {
            config_dir: None,
            ..env
        };
        let mut sink = Vec::new();
        fix_up_secure_config(&env, paths(&repo, &root), &mut sink).expect("no fix-up is no error");
        fix_up_layers(&env, paths(&repo, &root), &mut sink).expect("no fix-up is no error");
        assert!(sink.is_empty());
        assert!(!repo.join("config-id").exists());
        assert!(!root.join(".jj").join("workspace-config-id").exists());
    }

    /// A jj-lib failure other than a bad id is the CLI's "Failed to determine the secure config
    /// for a repo" — here a `<config_dir>` that is a regular file, so nothing can be created in it.
    #[test]
    fn a_fix_up_that_cannot_write_is_the_clis_secure_config_error() {
        let tmp = tempfile::tempdir().unwrap();
        let (env, repo, root) = legacy_workspace(tmp.path(), "ws", "[a]\nb = 1\n", None);
        std::fs::write(tmp.path().join("cfg"), "a file, not a dir").unwrap();
        let mut sink = Vec::new();
        let err = fix_up_layers(&env, paths(&repo, &root), &mut sink).expect_err("an uncreatable dir refuses");
        assert!(
            err.to_string()
                .starts_with("config error: Failed to determine the secure config for a repo\nCaused by:"),
            "{err}"
        );
        assert!(sink.is_empty());
    }

    /// The kind comes from the id file's STATE: a copy forks under a NEW id (`ConfigCopied`), a
    /// move re-points the metadata silently, and a deleted secure dir comes back under the SAME
    /// id (`ConfigRegenerated`).
    #[test]
    fn copied_moved_and_regenerated_are_told_apart_by_the_id_file() {
        let tmp = tempfile::tempdir().unwrap();
        let (env, repo_a, root_a) = legacy_workspace(tmp.path(), "a", "[a]\nb = 1\n", None);
        fix_up_layers(&env, paths(&repo_a, &root_a), &mut Vec::new()).expect("A migrates");
        let id_a = std::fs::read_to_string(repo_a.join("config-id")).unwrap();
        let repos = tmp.path().join("cfg/jj/repos");

        // Copied: B carries A's id while A still exists.
        let root_b = tmp.path().join("b");
        let repo_b = root_b.join(".jj").join("repo");
        std::fs::create_dir_all(&repo_b).unwrap();
        std::fs::write(repo_b.join("config-id"), &id_a).unwrap();
        let mut sink = Vec::new();
        fix_up_layers(&env, paths(&repo_b, &root_b), &mut sink).expect("B forks");
        assert_eq!(kinds(&sink), [crate::WarningKind::ConfigCopied]);
        let id_b = std::fs::read_to_string(repo_b.join("config-id")).unwrap();
        assert_ne!(id_b, id_a);
        assert_eq!(
            std::fs::read_to_string(repos.join(&id_b).join("config.toml")).unwrap(),
            "[a]\nb = 1\n"
        );

        // Moved: A renamed to C — no warning, the metadata now records C, the id unchanged.
        let root_c = tmp.path().join("c");
        std::fs::rename(&root_a, &root_c).unwrap();
        let repo_c = root_c.join(".jj").join("repo");
        let mut sink = Vec::new();
        fix_up_layers(&env, paths(&repo_c, &root_c), &mut sink).expect("C re-points");
        assert!(sink.is_empty(), "{sink:?}");
        assert_eq!(std::fs::read_to_string(repo_c.join("config-id")).unwrap(), id_a);
        let metadata = jj_lib::secure_config::read_metadata(&repos.join(&id_a)).unwrap();
        assert_eq!(
            jj_lib::secure_config::metadata_path(&metadata).unwrap(),
            Some(repo_c.as_path())
        );

        // Regenerated: C's secure dir deleted — back under the same id, with jj-lib's notice.
        std::fs::remove_dir_all(repos.join(&id_a)).unwrap();
        let mut sink = Vec::new();
        fix_up_layers(&env, paths(&repo_c, &root_c), &mut sink).expect("C regenerates");
        assert_eq!(kinds(&sink), [crate::WarningKind::ConfigRegenerated]);
        assert!(sink[0]
            .message
            .starts_with("Per-repo config not found. Generating an empty one."));
        assert!(repos.join(&id_a).join("metadata.binpb").exists());
        assert_eq!(std::fs::read_to_string(repo_c.join("config-id")).unwrap(), id_a);
    }

    // ── Story 9.20 readers ───────────────────────────────────────────────────

    #[test]
    fn git_object_hash_reads_both_hashes_and_refuses_another() {
        let builtin = load_with(&bare_env(), None, NO_COMMAND).expect("the bare stack loads");
        assert!(matches!(super::git_object_hash(&builtin), Ok(crate::ObjectHash::Sha1)));
        let sha256 = stack_with("git.object-hash = \"sha256\"\n");
        assert!(matches!(super::git_object_hash(&sha256), Ok(crate::ObjectHash::Sha256)));
        let md5 = stack_with("git.object-hash = \"md5\"\n");
        assert!(super::git_object_hash(&md5).is_err());
    }

    #[test]
    fn git_push_remotes_reads_a_list_a_string_or_nothing() {
        let unset = load_with(&bare_env(), None, NO_COMMAND).expect("the bare stack loads");
        assert_eq!(super::git_push_remotes(&unset).unwrap(), None);
        let list = stack_with("git.push = [\"a\", \"b\"]\n");
        assert_eq!(
            super::git_push_remotes(&list).unwrap(),
            Some(vec!["a".to_owned(), "b".to_owned()])
        );
        let text = stack_with("git.push = \"up\"\n");
        assert_eq!(super::git_push_remotes(&text).unwrap(), Some(vec!["up".to_owned()]));
        let wrong = stack_with("git.push = 1\n");
        assert!(super::git_push_remotes(&wrong).is_err());
    }

    // ── Story 9.30 readers ───────────────────────────────────────────────────

    #[test]
    fn git_fetch_remotes_reads_a_list_a_string_or_nothing() {
        let unset = load_with(&bare_env(), None, NO_COMMAND).expect("the bare stack loads");
        assert_eq!(super::git_fetch_remotes(&unset).unwrap(), None);
        let list = stack_with("git.fetch = [\"up\", \"origin\"]\n");
        assert_eq!(
            super::git_fetch_remotes(&list).unwrap(),
            Some(vec!["up".to_owned(), "origin".to_owned()])
        );
        let text = stack_with("git.fetch = \"up\"\n");
        assert_eq!(super::git_fetch_remotes(&text).unwrap(), Some(vec!["up".to_owned()]));
        let wrong = stack_with("git.fetch = 1\n");
        assert!(super::git_fetch_remotes(&wrong).is_err());
        assert_eq!(
            super::git_push_remotes(&text).unwrap(),
            None,
            "git.fetch is not git.push"
        );
    }

    #[test]
    fn remote_fetch_expression_parses_the_named_field_or_reports_none() {
        use super::{remote_fetch_expression, FetchField};
        use jj_lib::ref_name::RemoteName;

        let config = stack_with("[remotes.origin]\nfetch-bookmarks = \"main | feat*\"\nfetch-tags = \"v*\"\n");
        let origin = RemoteName::new("origin");
        let bookmarks = remote_fetch_expression(&config, origin, FetchField::Bookmarks)
            .unwrap()
            .expect("set")
            .to_matcher();
        assert!(bookmarks.is_match("main") && bookmarks.is_match("feat1") && !bookmarks.is_match("other"));
        let tags = remote_fetch_expression(&config, origin, FetchField::Tags)
            .unwrap()
            .expect("set")
            .to_matcher();
        assert!(tags.is_match("v1") && !tags.is_match("x1"));
        assert!(
            remote_fetch_expression(&config, RemoteName::new("up"), FetchField::Tags)
                .unwrap()
                .is_none()
        );
        let only_tags = stack_with("[remotes.origin]\nfetch-tags = \"v*\"\n");
        assert!(remote_fetch_expression(&only_tags, origin, FetchField::Bookmarks)
            .unwrap()
            .is_none());

        let broken = stack_with("[remotes.origin]\nfetch-bookmarks = \"glob:(\"\n");
        let super::ConfigError::Load { reason, hints, .. } =
            remote_fetch_expression(&broken, origin, FetchField::Bookmarks).expect_err("a syntax error");
        assert_eq!(
            reason,
            "Invalid `remotes.origin.fetch-bookmarks`: Syntax error\nCaused by:  --> 1:7\n  |\n1 | glob:(\n  |       \
             ^---\n  |\n  = expected <expression>"
        );
        assert_eq!(
            hints,
            [
                "See https://docs.jj-vcs.dev/latest/revsets/ or use `jj help -k revsets` for revsets syntax and how \
                 to quote symbols."
            ]
        );
        assert!(
            remote_fetch_expression(&broken, origin, FetchField::Tags).is_ok(),
            "only the field asked for is parsed"
        );
    }

    /// A string-pattern kind error: the CLI's numbered `Caused by:` list (the pest diagram, then the
    /// unknown kind) and its "Try prefixing" hint.
    #[test]
    fn remote_pattern_with_an_unknown_kind_refuses_with_the_cli_text_and_hint() {
        use super::{remote_fetch_expression, FetchField};
        use jj_lib::ref_name::RemoteName;

        let broken = stack_with("[remotes.origin]\nfetch-tags = \"bogus:x\"\n");
        let super::ConfigError::Load { reason, hints, .. } =
            remote_fetch_expression(&broken, RemoteName::new("origin"), FetchField::Tags).expect_err("an unknown kind");
        assert_eq!(
            reason,
            "Invalid `remotes.origin.fetch-tags`: Invalid string pattern\nCaused by:\n1:  --> 1:1\n  |\n1 | bogus:x\n  \
             | ^-----^\n  |\n  = Invalid string pattern\n2: Invalid string pattern kind `bogus:`"
        );
        assert_eq!(
            hints,
            ["Try prefixing with one of `exact:`, `glob:`, `regex:`, `substring:`, or one of these with `-i` suffix \
              added (e.g. `glob-i:`) for case-insensitive matching"]
        );
    }

    #[test]
    fn remote_settings_reads_every_entry_and_returns_the_named_one() {
        let config = stack_with("[remotes.origin]\nfetch-bookmarks = \"main\"\n[remotes.up]\nfetch-tags = \"v*\"\n");
        let origin = super::remote_settings(&config, "origin")
            .unwrap()
            .expect("origin's entry");
        assert_eq!(origin.fetch_bookmarks.as_deref(), Some("main"));
        assert!(super::remote_settings(&config, "nope").unwrap().is_none());
        let broken = stack_with("[remotes]\nup = 1\n[remotes.origin]\nfetch-bookmarks = \"main\"\n");
        assert!(
            super::remote_settings(&broken, "origin").is_err(),
            "a malformed entry of any remote refuses"
        );
        assert!(
            git_import_options(&config).is_ok_and(|options| options.remote_auto_track_bookmarks.is_empty()),
            "an entry without auto-track-bookmarks tracks nothing"
        );
    }

    // ── Story 9.54 closing run: `bookmark create`'s auto-track matchers ──────

    #[test]
    fn new_bookmark_matchers_union_both_fields_per_remote_in_name_order() {
        let config = stack_with(concat!(
            "[remotes.zeta]\nauto-track-created-bookmarks = \"glob:z*\"\n",
            "[remotes.both]\nauto-track-bookmarks = \"glob:feat*\"\n",
            "auto-track-created-bookmarks = \"exact:other\"\n",
            "[remotes.plain]\nauto-track-bookmarks = \"glob:feat*\"\n",
            "[remotes.neither]\nfetch-tags = \"v*\"\n",
        ));
        let matchers = super::remote_auto_track_bookmarks_for_new_bookmarks(&config).unwrap();
        let names: Vec<&str> = matchers.keys().map(|name| name.as_str()).collect();
        assert_eq!(
            names,
            ["both", "plain", "zeta"],
            "name order; no entry without either field"
        );
        let both = &matchers[jj_lib::ref_name::RemoteName::new("both")];
        assert!(both.is_match("feature") && both.is_match("other") && !both.is_match("main"));
        let plain = &matchers[jj_lib::ref_name::RemoteName::new("plain")];
        assert!(plain.is_match("feature") && !plain.is_match("other"));
        let zeta = &matchers[jj_lib::ref_name::RemoteName::new("zeta")];
        assert!(zeta.is_match("zap") && !zeta.is_match("feature"));
        assert!(
            git_import_options(&config).is_ok_and(|options| options.remote_auto_track_bookmarks.len() == 2),
            "the import matchers still read `auto-track-bookmarks` alone"
        );
    }

    #[test]
    fn new_bookmark_matchers_refuse_a_broken_field_with_the_cli_text() {
        const SYNTAX_HINT: &str =
            "See https://docs.jj-vcs.dev/latest/revsets/ or use `jj help -k revsets` for revsets \
                                   syntax and how to quote symbols.";
        let created = stack_with("[remotes.origin]\nauto-track-created-bookmarks = \"(\"\n");
        let crate::ConfigError::Load { reason, hints, .. } =
            super::remote_auto_track_bookmarks_for_new_bookmarks(&created).expect_err("a broken field refuses");
        assert_eq!(
            reason,
            "Invalid `remotes.origin.auto-track-created-bookmarks`: Syntax error\nCaused by:  --> 1:2\n  |\n1 | (\n  \
             |  ^---\n  |\n  = expected <expression>"
        );
        assert_eq!(hints, [SYNTAX_HINT]);
        assert!(
            git_import_options(&created).is_ok(),
            "the import options never read auto-track-created-bookmarks"
        );
        let plain = stack_with("[remotes.origin]\nauto-track-bookmarks = \"(\"\n");
        let result = super::remote_auto_track_bookmarks_for_new_bookmarks(&plain);
        assert!(
            matches!(&result, Err(crate::ConfigError::Load { reason, hints, .. })
                if reason.starts_with("Invalid `remotes.origin.auto-track-bookmarks`: ") && hints == &[SYNTAX_HINT]),
            "a broken auto-track-bookmarks refuses: {result:?}"
        );
        let entry = stack_with("[remotes]\norigin = 1\n");
        assert!(super::remote_auto_track_bookmarks_for_new_bookmarks(&entry).is_err());
    }

    /// The CLI's `line-range-arg` migration (Story 9.9): updated to a one-element
    /// `line-range-args`, deleted when that key is already there, refused for a non-string — each
    /// layer on its own, its description naming the source the way the CLI's warning does. A
    /// (non-inline) table-valued `line-range-arg` is skipped with an empty description, and the
    /// apply half on a layer without `fix.tools` returns the CLI's generic deprecation text.
    #[test]
    fn migrate_rewrites_a_deprecated_line_range_arg_as_the_cli_does() {
        use jj_lib::config::{ConfigLayer, ConfigSource, StackedConfig};

        let layer = |source, toml: &str| ConfigLayer::parse(source, toml).expect("toml");
        let mut config = StackedConfig::empty();
        config.add_layer(layer(
            ConfigSource::User,
            "fix.tools.u.line-range-arg = \"--l=$first\"\n",
        ));
        config.add_layer(layer(
            ConfigSource::Repo,
            "[fix.tools.r]\nline-range-arg = '--r'\nline-range-args = ['--new']\n[fix.tools.plain]\ncommand = 'x'\n",
        ));
        config.add_layer(layer(ConfigSource::Workspace, "fix.tools = 1\n"));
        let deprecations = super::migrate(&mut config).expect("migrates");
        assert_eq!(
            deprecations,
            [
                (
                    ConfigSource::User,
                    "replace fix.tools.u.line-range-arg with fix.tools.u.line-range-args = [\"--l=$first\"]".to_owned()
                ),
                (
                    ConfigSource::Repo,
                    "remove fix.tools.r.line-range-arg (ignored because fix.tools.r.line-range-args is set)".to_owned()
                ),
            ]
        );
        let user = &config.layers()[0];
        assert!(matches!(user.look_up_item("fix.tools.u.line-range-arg"), Ok(None)));
        let migrated = user.look_up_item("fix.tools.u.line-range-args");
        assert_eq!(
            migrated.ok().flatten().map(ToString::to_string).as_deref(),
            Some("[\"--l=$first\"]"),
            "the layer holds the new key"
        );
        assert!(
            super::migrate(&mut config).expect("again").is_empty(),
            "nothing is left to migrate"
        );

        let mut broken = StackedConfig::empty();
        broken.add_layer(layer(ConfigSource::User, "fix.tools.t.line-range-arg = 1\n"));
        let err = super::migrate(&mut broken).expect_err("a non-string refuses");
        assert!(
            matches!(&err, crate::ConfigError::Load { reason, hints, .. }
                if reason.starts_with("Migration failed\nCaused by:\n1: Invalid type or value for fix.tools.t.line-range-arg\n2: ")
                    && hints.is_empty()),
            "no file, no hint: {err:?}"
        );
        let mut from_file = StackedConfig::empty();
        let mut file_layer = layer(ConfigSource::Repo, "fix.tools.t.line-range-arg = 1\n");
        file_layer.path = Some(std::path::PathBuf::from("/x/config.toml"));
        from_file.add_layer(file_layer);
        let crate::ConfigError::Load { reason, hints, .. } = super::migrate(&mut from_file).expect_err("refuses");
        assert!(
            reason.starts_with("Migration failed\nCaused by:\n") && !reason.contains("/x/config.toml"),
            "the file moved to the hint: {reason}"
        );
        assert_eq!(hints, ["Check the config file: /x/config.toml"]);

        // A table-valued `line-range-arg`: `delete_value` refuses a (non-inline) table, so the
        // CLI's rule skips that tool — an empty description, the table left in place.
        let mut table_valued = StackedConfig::empty();
        table_valued.add_layer(layer(ConfigSource::User, "[fix.tools.t.line-range-arg]\nx = 1\n"));
        let deprecations = super::migrate(&mut table_valued).expect("a table is skipped");
        assert_eq!(deprecations, [(ConfigSource::User, String::new())]);
        assert!(
            matches!(
                table_valued.layers()[0].look_up_table("fix.tools.t.line-range-arg"),
                Ok(Some(_))
            ),
            "the table stays"
        );

        // The apply half on a layer `matches` would skip: the CLI's generic text.
        let mut no_tools = layer(ConfigSource::User, "");
        assert_eq!(
            super::line_range_arg_apply(&mut no_tools).expect("applies"),
            "`fix.tools.<name>.line-range-arg` is deprecated; use `line-range-args` instead."
        );
    }

    /// One "Deprecated <source> config" warning per migration, the source worded as the CLI's.
    #[test]
    fn deprecation_warnings_word_every_source_as_the_cli_does() {
        use jj_lib::config::ConfigSource as S;

        let warnings = super::deprecation_warnings(
            [
                S::Default,
                S::System,
                S::EnvBase,
                S::EnvOverrides,
                S::User,
                S::Repo,
                S::Workspace,
                S::CommandArg,
            ]
            .into_iter()
            .map(|source| (source, "d".to_owned()))
            .collect(),
        );
        let messages: Vec<&str> = warnings.iter().map(|w| w.message.as_str()).collect();
        assert_eq!(
            messages,
            [
                "Deprecated default-provided config: d",
                "Deprecated system-level config: d",
                "Deprecated environment-provided config: d",
                "Deprecated environment-provided config: d",
                "Deprecated user-level config: d",
                "Deprecated repo-level config: d",
                "Deprecated workspace-level config: d",
                "Deprecated CLI-provided config: d",
            ]
        );
        assert!(warnings.iter().all(|w| w.kind == crate::WarningKind::ConfigDeprecated));
    }
}
