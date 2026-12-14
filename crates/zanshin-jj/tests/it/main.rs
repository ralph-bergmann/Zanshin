// SPDX-License-Identifier: MIT

//! `zanshin-jj`'s integration tests: ONE test binary (Story 9.55). Every former `tests/<name>.rs`
//! binary is the module `<name>` here, so its tests are named `<name>::<test>`; a new
//! integration-test file is a new module below.
//!
//! All modules share one process environment, which therefore has exactly one writer:
//! `test_helpers::pin_test_env`, called first by every test that reads the environment through
//! jj. A test that needs a different environment — repoint or unset a variable, adopt a
//! login-shell environment — starts with `test_helpers::own_process!` and runs as the only
//! test of a child process of this binary, so the shared environment never changes after the pin.

/// `jj bookmark list --all-remotes`' options — the row set the read returned before Story 9.19
/// gave it the CLI's filters, which the callers outside the list tests still want.
pub(crate) fn all_remotes() -> zanshin_jj::BookmarkListOptions {
    zanshin_jj::BookmarkListOptions {
        all_remotes: true,
        ..Default::default()
    }
}

/// The CLI's revset-syntax hint, the one `Hint: ` line a `remotes.<name>.*` syntax error prints
/// (Story 9.60).
pub(crate) const REVSET_SYNTAX_HINT: &str =
    "See https://docs.jj-vcs.dev/latest/revsets/ or use `jj help -k revsets` for revsets syntax and how to quote symbols.";

/// The CLI's `Config error:` text, without the label, for `remotes.origin.<field> = "glob:("`
/// (Story 9.60): the first line, then the parse error's `Caused by:` caret diagram.
pub(crate) fn glob_paren_error(field: &str) -> String {
    format!(
        "Invalid `remotes.origin.{field}`: Syntax error\nCaused by:  --> 1:7\n  |\n1 | glob:(\n  |       ^---\n  |\n  = \
         expected <expression>"
    )
}

mod api_stability;
mod arg_refusals;
mod bookmark_move;
mod bookmark_ops;
mod bookmark_tracking;
mod bookmarks;
mod broken_templates;
mod change;
mod change_id_look;
mod change_id_prefix;
mod clone_cancel;
mod clone_config;
mod clone_init;
mod commit;
mod commit_contents;
mod commit_views;
mod concurrent_writes;
mod config;
mod config_cmd;
mod config_cmd_user;
mod config_identity;
mod config_user_layer;
mod content_ops;
mod convert;
mod convert_alias_write_failure;
mod creation_warnings;
mod detect;
mod diff;
mod diffedit;
mod drop_actions;
mod duplicate;
mod file_chmod;
mod file_delete;
mod file_edit;
mod file_reads;
mod file_track_home_git_ignore;
mod file_track_untrack;
mod find_repo_root;
mod fix;
mod git_colocation;
mod git_fetch_parity;
mod git_remotes;
mod git_sync;
mod graph;
mod graph_topology;
mod hunks;
mod id_prefix_context;
mod ignore;
mod login_shell_environment;
mod metaedit;
mod movement;
mod mutate;
mod network_cancel;
mod new_insert;
mod op_abandon;
mod op_integrate;
mod op_log;
mod op_restore_revert;
mod op_show_diff;
mod op_support;
mod op_workspace_name;
mod parallelize_arrange;
mod push;
mod push_remotes;
mod real_shapes;
mod rebase;
mod redo;
mod remote_changes;
mod remotes;
mod remotes_write;
mod repo;
mod resolve;
mod restore_tree;
mod revert;
mod revset;
mod revset_search;
mod secure_config_fixups;
mod secure_config_fixups_user;
mod select_tree;
mod simplify_parents;
mod snapshot_colocated;
mod snapshot_precondition;
mod snapshot_watchman;
mod squash_split;
mod status;
mod tag_ops;
mod templates;
mod view;
mod warnings;
mod when_commands;
mod working_copy_argument;
mod workspace;
mod workspace_add;
mod workspace_ops;
mod workspace_update_stale;
