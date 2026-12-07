// SPDX-License-Identifier: MIT

//! The differential parity oracle (Story 9.47): the same operation through `zanshin-jj`
//! (repo A) and through the stock jj CLI at the pin (repo B), compared by meaning.
//!
//! Every scenario is its own test. It fails when the two repos differ in an aspect the ledger
//! (`ledger.rs`) does not list for it, when a ledgered divergence no longer happens, or when both
//! sides agree on another outcome than the scenario expects.

use std::collections::BTreeMap;
use std::collections::BTreeSet;
use std::ffi::OsStr;
use std::path::Path;

mod card_menu_commands;
mod change_id_look;
mod compare;
mod diff_color_words;
mod diff_revisions;
mod driver;
mod drop_menu_commands;
mod git_scenarios;
mod harness;
mod hints;
mod ledger;
mod log_at_operation;
mod prompt;
mod refusal_order;
mod remote_refusals;
mod scenarios;
mod state;
mod tag_list;

/// One `#[test]` per scenario id, so they run in parallel and fail individually. The same id
/// lists also yield `SCENARIO_IDS`, so a table entry without a test cannot slip through.
///
/// Each id names the outcome both sides must agree on (`id => Done`): `Done` (an operation that
/// is not a snapshot), `NoOp` (none) or `Refused` (`compare::Expect`).
///
/// The ids after `own_process:` change the process environment (a scenario's user config —
/// creation scenarios since Story 9.57, operation scenarios since Story 9.41), so each runs as the only test of a child process of this binary
/// (`test_helpers::reran_in_own_process` — `own_process!` takes a literal, not `stringify!`).
macro_rules! parity {
    ($($id:ident => $expect:ident),* $(,)?; own_process: $($own:ident => $own_expect:ident),* $(,)?) => {
        const SCENARIO_IDS: &[(&str, compare::Expect)] = &[
            $((stringify!($id), compare::Expect::$expect),)*
            $((stringify!($own), compare::Expect::$own_expect)),*
        ];
        $(
            #[test]
            fn $id() {
                test_helpers::pin_test_env();
                let found = harness::run(stringify!($id), compare::Expect::$expect);
                ledger::assert_matches_ledger(stringify!($id), &found);
            }
        )*
        $(
            #[test]
            fn $own() {
                if test_helpers::reran_in_own_process(module_path!(), stringify!($own)) {
                    return;
                }
                test_helpers::pin_test_env();
                let found = harness::run(stringify!($own), compare::Expect::$own_expect);
                ledger::assert_matches_ledger(stringify!($own), &found);
            }
        )*
    };
}

parity!(
    describe_gui_text => Done,
    describe_cli_text => Done,
    new_on_wc => Done,
    new_merge => Done,
    new_conflicting_merge => Done,
    abandon_middle => Done,
    abandon_wc => Done,
    abandon_several_ancestor_first => Done,
    abandon_several_named_twice => Done,
    abandon_hidden_only => NoOp,
    abandon_hidden_with_visible => Done,
    abandon_relative_date_pinned_timestamp => Done,
    edit_parent => Done,
    edit_wc => NoOp,
    edit_discardable_wc => NoOp,
    edit_immutable_wc => Refused,
    edit_conflicted_merge => Done,
    describe_conflicted_at => Done,
    bookmark_create_on_conflicted_at => Done,
    undo_after_describe => Done,
    bookmark_create => Done,
    bookmark_create_existing => Refused,
    bookmark_delete => Done,
    config_set_repo => NoOp,
    config_set_with_dirty_wc => NoOp,
    snapshot_modified_file => NoOp,
    snapshot_then_describe => Done,
    describe_immutable => Refused,
    new_unresolvable_immutable => Refused,
    bookmark_create_unresolvable_immutable => Refused,
    undo_unresolvable_immutable => Refused,
    new_unresolvable_trunk => Done,
    bookmark_create_unresolvable_trunk => Done,
    describe_root => Refused,
    describe_no_change => NoOp,
    undo_no_change => Done,
    describe_commit_trailers => Done,
    restore_from => Done,
    restore_no_args => Done,
    restore_exact_file_keeps_paths_below_it => Done,
    absorb => Done,
    absorb_from_two_ancestors => Done,
    absorb_from_undescribed_at => Done,
    undo_cross_workspace => Refused,
    redo_after_undo => Done,
    redo_nothing => Refused,
    redo_stack => Done,
    redo_cross_workspace => Refused,
    redo_of_a_redo => Done,
    op_abandon_single => Done,
    op_abandon_nothing => NoOp,
    op_abandon_range => Done,
    op_abandon_current_refused => Refused,
    op_abandon_root_refused => Refused,
    redo_cross_workspace_allowed => Done,
    op_abandon_bounded => Done,
    op_abandon_merge_refused => Refused,
    op_abandon_working_copy_not_updated => Done,
    op_restore_earlier => Done,
    op_restore_current => NoOp,
    op_restore_root => Done,
    op_restore_what_repo => Done,
    op_restore_what_remote_tracking => Done,
    op_restore_not_found => Refused,
    op_revert_default => Done,
    op_revert_rebases_descendants => Done,
    op_revert_twice => Done,
    op_revert_root_refused => Refused,
    op_revert_merge_refused => Refused,
    op_revert_what_remote_tracking => Done,
    op_integrate_in_log => NoOp,
    init_colocated => Done,
    init_no_colocate => Done,
    workspace_add_default => Done,
    workspace_add_name_revisions_message => Done,
    workspace_add_sparse_empty => Done,
    workspace_add_colocated => Done,
    workspace_add_no_colocate => Done,
    workspace_add_default_immutable_ancestor => Done,
    workspace_add_revset_config => Done,
    update_stale_clean => NoOp,
    update_stale_not_stale => NoOp,
    update_stale_dirty => Done,
    update_stale_colocated => Done,
    auto_update_stale_snapshot => NoOp,
    squash_wc_into_parent => Done,
    squash_revision => Done,
    squash_merge_refused => Refused,
    squash_from_into => Done,
    squash_into_wc_noop => NoOp,
    squash_path_with_revision => Done,
    squash_keep_emptied => Done,
    squash_use_destination_message => Done,
    squash_message => Done,
    squash_plan_as_message => Done,
    split_paths_message => Done,
    split_paths_editor => Done,
    split_all_selected => Done,
    split_none_selected => Done,
    split_parallel => Done,
    split_insert_after => Done,
    split_insert_before => Done,
    split_onto => Done,
    split_legacy_bookmarks_off => Done,
    squash_from_into_descendant => Done,
    squash_from_two_into => Done,
    squash_from_into_path => Done,
    split_parallel_bookmark => Done,
    split_parallel_bookmark_legacy_off => Done,
    commit_everything => Done,
    commit_two_of_three_paths => Done,
    commit_empty_wc_empty_message => Done,
    commit_unmatched_path => Done,
    commit_unchanged_path => Done,
    commit_bookmark_on_wc => Done,
    commit_advance_bookmarks => Done,
    commit_advance_bookmarks_disabled => Done,
    commit_wc_with_child => Done,
    commit_two_workspaces_on_wc => Done,
    commit_without_working_copy => Done,
    file_list_without_working_copy => Done,
    commit_trailers => Done,
    commit_advance_merge_parents => Done,
    commit_immutable_wc_with_child => Done,
    commit_path_outside_repo => Refused,
    commit_advance_bad_pattern => Refused,
    commit_advance_not_a_list => Refused,
    new_advance_bookmarks => Done,
    new_advance_bookmarks_disabled => Done,
    new_advance_interior => Done,
    new_merge_advance_none => Done,
    new_advance_bad_pattern => Refused,
    new_merge_ignores_bad_pattern => Done,
    commit_path_escapes_repo => Refused,
    split_tool_sections_1_3 => Done,
    split_tool_mode_only => Done,
    split_tool_sections_no_mode => Done,
    split_tool_mode_and_sections => Done,
    commit_tool_sections_1_3 => Done,
    squash_tool_sections_1_3 => Done,
    restore_path_escapes_repo => Refused,
    squash_path_escapes_repo => Refused,
    split_path_escapes_repo => Refused,
    absorb_path_escapes_repo => Refused,
    commit_path_dot_components => Done,
    new_insert_after_two_children => Done,
    new_insert_before => Done,
    new_on_bookmark => Done,
    new_on_unknown_name => Refused,
    new_on_empty_revset => Refused,
    new_on_duplicate_names => Done,
    new_insert_before_empty_wc => Done,
    new_insert_after_and_before => Done,
    new_insert_after_immutable_child => Refused,
    new_insert_after_no_advance => Done,
    new_insert_loop => Refused,
    new_merge_with_root => Done,
    new_duplicate_parents => Done,
    init_missing_destination => Done,
    init_over_git_colocate => Done,
    init_over_git_no_colocate => Refused,
    clone_default => Done,
    clone_no_colocate => Done,
    clone_remote_name => Done,
    clone_branch => Done,
    clone_empty_source => Done,
    clone_non_empty_destination => Refused,
    push_bare => NoOp,
    push_bookmark => Done,
    push_all => Done,
    push_tracked => Done,
    push_deleted => Done,
    push_change => Done,
    push_named => Done,
    push_dry_run => NoOp,
    push_nothing_changed => NoOp,
    push_unmatched_remote => Done,
    push_no_matching_remote => Refused,
    push_skip_undescribed => Done,
    push_abort_undescribed => Refused,
    push_tag => Done,
    push_two_remotes => Done,
    push_bare_skip_undescribed => Done,
    push_bare_new_tag => Done,
    push_revision => Done,
    push_all_two_remotes_one_refuses => Done,
    push_all_one_remote_left_empty => Done,
    push_all_with_bookmark_refused => Refused,
    push_all_with_bookmark_refused_dirty_wc => Refused,
    push_sign_on_push_revset => Done,
    push_sign_on_push_malformed => Refused,
    push_sign_on_push_deprecated => Done,
    push_immutable_heads_none => Done,
    push_immutable_undescribed_refused => Refused,
    push_immutable_on_remote_pushes => Done,
    push_change_template_fileset_alias => Done,
    eval_revset_fileset_alias => NoOp,
    status_merge_copy_from_second_parent => NoOp,
    log_default_builtin_log_alias => NoOp,
    describe_empty_trailers => Done,
    describe_broken_template => Refused,
    new_description => Done,
    new_description_trailers => Done,
    workspace_add_trailers => Done,
    squash_message_trailers => Done,
    squash_editor_trailers => Done,
    squash_custom_draft => Done,
    squash_plan_custom_draft_as_message => Done,
    split_message_trailers => Done,
    split_editor_trailers => Done,
    split_editor_default_description => Done,
    push_change_custom_template => Done,
    push_change_empty_template => Refused,
    squash_use_destination_trailers => Done,
    squash_single_description_trailers => Done,
    split_editor_undescribed_trailers => Done,
    split_parallel_editor_trailers => Done,
    commit_empty_message_trailers => Done,
    workspace_add_no_message_trailers => Done,
    describe_environment_trailers => Done,
    squash_broken_draft_template => Refused,
    push_change_shortest_template => Done,
    push_change_broken_template => Refused,
    abandon_broken_template_aliases => Refused,
    abandon_broken_short_prefixes => Refused,
    abandon_bad_template_alias_entry => Done,
    abandon_diagnosed_short_prefixes => Done,
    squash_plan_edited_trailer_deleted => Done,
    squash_plan_edited_unchanged => Done,
    split_edited_trailer_deleted => Done,
    split_edited_unchanged => Done,
    new_description_config_ui_color => Done,
    workspace_add_bad_template_alias => Done,
    workspace_add_diagnosed_short_prefixes => Done,
    squash_use_destination_edited => Done,
    squash_undescribed_edited => Done,
    workspace_add_immutable_at => Done,
    bookmark_create_auto_track_created => Done,
    bookmark_create_auto_track_existing => Done,
    bookmark_create_auto_track_broken => Refused,
    bookmark_create_auto_track_union => Done,
    bookmark_move_forward => Done,
    bookmark_move_backwards_warns => Done,
    bookmark_move_backwards_allowed => Done,
    bookmark_move_from => Done,
    bookmark_move_from_short_prefix => Done,
    interdiff_from_short_commit_prefix => NoOp,
    interdiff_from_short_change_prefix => NoOp,
    describe_short_change_prefix => Done,
    abandon_short_change_prefix => Done,
    new_short_change_prefix => Done,
    describe_divergent_change => Refused,
    bookmark_move_names_and_from => Done,
    bookmark_move_conflicted_to_descendant => Done,
    bookmark_advance_from_config => Done,
    bookmark_move_noop => NoOp,
    bookmark_move_unknown_name => NoOp,
    bookmark_move_to_revset => Done,
    bookmark_move_to_bookmark => Done,
    bookmark_move_to_two_commits_refused => Refused,
    bookmark_move_empty_target => Done,
    bookmark_advance_default => Done,
    bookmark_advance_named => Done,
    bookmark_advance_backwards_refused => Refused,
    bookmark_rename => Done,
    bookmark_rename_onto_existing_refused => Refused,
    bookmark_rename_overwrite => Done,
    bookmark_rename_missing => Refused,
    bookmark_rename_same_refused => Refused,
    bookmark_rename_same_overwrite => NoOp,
    bookmark_rename_tracked_pushed => Done,
    remote_add_quoted_name => Done,
    remote_rename_quoted_names => Done,
    remote_remove_quoted_name => Done,
    bookmark_set_new => Done,
    bookmark_set_noop => Done,
    bookmark_set_backwards_warns => Done,
    bookmark_set_backwards_allowed => Done,
    bookmark_set_empty_target => Done,
    bookmark_set_empty_name_dirty_wc => Refused,
    bookmark_forget_local => Done,
    bookmark_forget_nothing => NoOp,
    bookmark_track_mixed_dirty_wc => Refused,
    bookmark_untrack_remote_with_symbol => Refused,
    bookmark_track_bad_pattern => Refused,
    bookmark_set_auto_track_created => Done,
    bookmark_set_resurrect_tracked => Done,
    bookmark_forget_tracked_pushed => Done,
    bookmark_forget_include_remotes => Done,
    bookmark_forget_untracked_remote_only => NoOp,
    bookmark_track_symbol => Done,
    bookmark_track_pattern_absent => Done,
    bookmark_track_already_tracked => NoOp,
    bookmark_track_remote_unmatched => NoOp,
    bookmark_untrack_symbol => Done,
    bookmark_untrack_pattern => Done,
    bookmark_untrack_not_tracked_and_git => NoOp,
    bookmark_untrack_remote_git => NoOp,
    tag_set_at => Done,
    tag_set_revision => Done,
    tag_set_existing_refused => Refused,
    tag_set_existing_allowed => Done,
    tag_set_noop => NoOp,
    tag_set_empty_target => Done,
    tag_set_empty_name_dirty_wc => Refused,
    tag_delete_glob => Done,
    tag_delete_tracked => Done,
    tag_delete_unmatched => NoOp,
    tag_delete_bad_pattern => Refused,
    tag_track_symbol => Done,
    tag_track_pattern => Done,
    tag_track_already_tracked => NoOp,
    tag_track_remote_unmatched => NoOp,
    tag_untrack_symbol => Done,
    tag_untrack_git_and_not_tracked => NoOp,
    tag_track_mixed_dirty_wc => Refused,
    tag_set_deleted_tracked => Done,
    tag_track_local_only_pattern => Done,
    tag_track_local_only_symbol => Done,
    tag_untrack_pattern => Done,
    tag_untrack_remote_with_symbol => Refused,
    file_chmod_x => Done,
    file_chmod_n => Done,
    file_chmod_revision => Done,
    file_chmod_unmatched => Done,
    file_chmod_immutable_root => Refused,
    file_chmod_symlink_refused => Refused,
    file_chmod_no_paths_dirty_wc => Refused,
    file_edit_at => Done,
    file_edit_revision => Done,
    file_edit_restore_descendants => Done,
    file_edit_new_file => Done,
    file_edit_nested_new_file => Done,
    file_edit_unchanged => NoOp,
    file_edit_directory_refused => Refused,
    file_edit_immutable_root => Refused,
    file_edit_conflict_unchanged => NoOp,
    file_edit_conflict_resolved => Done,
    file_edit_symlink_refused => Refused,
    file_edit_executable_kept => Done,
    file_edit_empty_content => Done,
    file_delete_at => Done,
    file_delete_revision => Done,
    file_delete_restore_descendants => Done,
    file_delete_unmatched => NoOp,
    file_delete_immutable_root => Refused,
    file_delete_directory_prefix => Done,
    file_delete_conflict => Done,
    file_delete_several_one_unmatched => Done,
    file_delete_no_paths_dirty_wc => Refused,
    bookmark_create_no_name_dirty_wc => Refused,
    bookmark_create_empty_name_dirty_wc => Refused,
    bookmark_delete_no_name_dirty_wc => Refused,
    file_track_no_path_dirty_wc => Refused,
    file_untrack_no_path_dirty_wc => Refused,
    git_colocation_status_colocated => NoOp,
    git_colocation_status_not_colocated => NoOp,
    git_colocation_enable => Done,
    git_colocation_enable_empty => NoOp,
    git_colocation_enable_already => NoOp,
    git_colocation_enable_git_dir_exists => Refused,
    git_colocation_disable => Done,
    git_colocation_disable_not_colocated => NoOp,
    git_colocation_disable_after_cli_enable => Done,
    git_colocation_enable_child => Done,
    git_colocation_disable_child => Done,
    git_colocation_enable_child_git_dir_exists => Refused,
    workspace_forget_other => Done,
    workspace_forget_current => Done,
    workspace_forget_two => Done,
    workspace_forget_unknown => NoOp,
    workspace_forget_colocated_worktree => Done,
    workspace_rename_new => Done,
    workspace_rename_same => NoOp,
    workspace_rename_existing_refused => Refused,
    workspace_rename_empty_dirty_wc => Refused,
    workspace_remove_dirty => Done,
    workspace_remove_colocated_worktree => Done,
    workspace_remove_two => Done,
    workspace_remove_unknown => NoOp,
    workspace_remove_default_refused => Refused,
    workspace_remove_deleted_dir_refused => Refused,
    workspace_remove_no_names_dirty_wc => Refused,
    fetch_default => Done,
    fetch_only_remote => Done,
    fetch_no_remote => Refused,
    fetch_unmatched_remote => Done,
    fetch_all_remotes => Done,
    fetch_branch_pattern => Done,
    fetch_tracked => Done,
    fetch_git_fetch_config => Done,
    fetch_remote_fetch_bookmarks => Done,
    fetch_nothing_new => NoOp,
    fetch_bad_remote_pattern => Refused,
    convert_colocated_default => Done,
    convert_import_default => Done,
    convert_import_invalid_source => Refused,
    convert_import_missing_parent => Refused,
    rebase_source_onto => Done,
    rebase_revision_onto_root => Done,
    rebase_revision_onto_descendant => Done,
    rebase_revision_insert_after => Done,
    rebase_revision_insert_before => Done,
    rebase_default_branch => NoOp,
    rebase_default_branch_moves => Done,
    rebase_branch_noop => NoOp,
    rebase_source_onto_descendant_refused => Refused,
    rebase_revision_onto_itself_refused => Refused,
    rebase_skip_emptied => Done,
    rebase_simplify_parents => Done,
    rebase_i1_source_insert_after => NoOp,
    rebase_i1_source_insert_before => NoOp,
    parallelize_two => Done,
    parallelize_one_noop => NoOp,
    rebase_i1_source_insert_after_merge => Done,
    rebase_i1_branch_insert_after => NoOp,
    rebase_i1_branch_insert_before => NoOp,
    rebase_immutable_refused => Refused,
    parallelize_child_becomes_a_merge => Done,
    parallelize_merge_child_keeps_outside_parent => Done,
    simplify_parents_revisions => Done,
    simplify_parents_source => Done,
    simplify_parents_multiple_with_descendants => Done,
    simplify_parents_default => Done,
    simplify_parents_custom_setting => Done,
    simplify_parents_linear_noop => NoOp,
    simplify_parents_diamond_noop => NoOp,
    simplify_parents_empty_setting_noop => NoOp,
    simplify_parents_root_refused => Refused,
    simplify_parents_immutable_refused => Refused,
    simplify_parents_source_two_merges => Done,
    simplify_parents_source_and_revisions => Done,
    simplify_parents_non_target_redundant_descendant => Done,
    simplify_parents_bad_setting_refused => Refused,
    simplify_parents_deprecated_setting_warns => NoOp,
    resolve_ours => Done,
    resolve_theirs => Done,
    resolve_tool_files => Done,
    resolve_non_wc_partial => Done,
    resolve_no_conflicts => Refused,
    resolve_sides_and_executable_refused => Refused,
    resolve_refusal_order_across_paths => Refused,
    resolve_modify_delete_theirs => Done,
    resolve_modify_delete_ours => Done,
    diffedit_tool_sections_1_3 => Done,
    diffedit_from_to => Done,
    diffedit_restore_descendants => Done,
    diffedit_nothing_changed => NoOp,
    restore_tree_tool_section_2 => Done,
    restore_tree_changes_in => Done,
    restore_tree_nothing_changed => NoOp,
    revert_onto_wc => Done,
    revert_two_revisions => Done,
    revert_insert_after => Done,
    revert_insert_before => Done,
    revert_onto_two_parents => Done,
    revert_conflict => Done,
    revert_description_template => Done,
    revert_two_revisions_insert_before => Done,
    revert_insert_after_merge_child => Done,
    revert_merge_commit => Done,
    revert_root_merge_succeeds => Done,
    revert_before_divergent_at => Done,
    squash_conflict => Done,
    split_conflict => Done,
    split_parallel_tool_conflict => Done,
    rebase_i1_source_insert_before_merge => Done,
    rebase_source_onto_itself_refused => Refused,
    rebase_several_revisions => Done,
    rebase_several_sources => Done,
    rebase_onto_two_parents => Done,
    rebase_insert_loop_refused => Refused,
    rebase_clap_conflict_dirty_wc => Refused,
    squash_clap_conflict_dirty_wc => Refused,
    split_clap_conflict_dirty_wc => Refused,
    new_clap_conflict_dirty_wc => Refused,
    restore_clap_conflict_dirty_wc => Refused,
    metaedit_message => Done,
    metaedit_revision_message => Done,
    metaedit_empty_message => Done,
    metaedit_update_change_id => Done,
    metaedit_two_revisions_message => Done,
    metaedit_two_paragraphs => Done,
    metaedit_update_author_timestamp => Done,
    metaedit_author => Done,
    metaedit_author_timestamp => Done,
    metaedit_update_author_noop => NoOp,
    metaedit_force_rewrite => Done,
    metaedit_root_refused => Refused,
    metaedit_unchanged_message_noop => NoOp,
    metaedit_clap_conflict_dirty_wc => Refused,
    duplicate_default => Done,
    duplicate_revision => Done,
    duplicate_onto_root => Done,
    duplicate_insert_after => Done,
    duplicate_insert_before => Done,
    duplicate_onto_two_parents => Done,
    duplicate_as_own_descendant => Done,
    duplicate_as_own_ancestor => Done,
    duplicate_two_revisions => Done,
    duplicate_root_refused => Refused,
    duplicate_description_template => Done,
    fix_default => Done,
    fix_source => Done,
    fix_path => Done,
    fix_include_unchanged_files => Done,
    fix_tool_timeout_key => Done,
    fix_nothing_to_fix => NoOp,
    fix_failing_tool => NoOp,
    fix_no_tools_refused => Refused,
    fix_deprecated_line_range_arg => Done,
    snapshot_deprecated_line_range_arg => NoOp,
    next_default => Done,
    next_edit => Done,
    next_two => Done,
    next_edit_two => Done,
    next_conflict => Done,
    prev_default => Done,
    prev_edit => Done,
    prev_two => Done,
    prev_conflict => Done,
    prev_zero_edit_noop => NoOp,
    next_ui_movement_edit => Done,
    next_no_edit_overrides_ui_movement_edit => Done,
    next_children_refused => Refused,
    next_nothing_found_refused => Refused,
    prev_nothing_found_refused => Refused,
    prev_edit_root_refused => Refused,
    next_ambiguous_refused => Refused,
    prev_offset_too_large_refused => Refused,
    next_edit_no_edit_clap_dirty_wc => Refused,
    next_conflict_offset_clap_dirty_wc => Refused;
    own_process:
    convert_import_unresolvable_immutable => Refused,
    convert_colocated_unresolvable_immutable => Done,
    convert_import_refs_step_config_fault => Refused,
    convert_colocated_refs_step_config_fault => Refused,
    clone_unresolvable_immutable => Refused,
    clone_sha256_remote => Done,
    clone_sha256_remote_explicit_sha1_refused => Refused,
    clone_bad_fetch_tags_pattern => Refused,
    init_when_commands_no_colocate => Done,
    init_when_commands_other_command => Done,
    describe_when_commands_trailers => Done,
    op_restore_custom_summary => Done,
    op_restore_broken_summary => Refused,
    describe_broken_op_summary => Refused,
    new_broken_commit_summary => Refused,
    abandon_broken_change_id_alias => Refused,
    status_wrong_typed_op_summary => Refused,
    op_integrate_broken_op_summary => Refused,
    update_stale_broken_commit_summary => Refused,
    describe_diagnosed_op_summary => Done,
    convert_colocated_when_commands_refs_fault => Refused,
    convert_import_when_commands_refs_fault => Refused,
);

/// Every scenario id the table and the creation list define, a duplicate kept.
fn defined_id_list() -> Vec<&'static str> {
    scenarios::scenarios()
        .iter()
        .map(|scenario| scenario.id)
        .chain(git_scenarios::CREATION_SCENARIOS.iter().map(|creation| creation.id))
        .collect()
}

/// Fails unless the test list `tests` and the defined ids `defined` name the same scenarios, and
/// no id is defined twice: the harness would run only the first of two table entries.
fn assert_one_test_per_scenario(tests: &[&str], defined: &[&str]) {
    assert_eq!(
        tests.iter().copied().collect::<BTreeSet<_>>(),
        defined.iter().copied().collect::<BTreeSet<_>>()
    );
    assert_eq!(defined.len(), tests.len(), "a scenario id is defined twice");
}

#[test]
fn every_scenario_has_a_test() {
    let tests: Vec<&str> = SCENARIO_IDS.iter().map(|(id, _)| *id).collect();
    assert_one_test_per_scenario(&tests, &defined_id_list());
    assert_eq!(SCENARIO_IDS.len(), 554);
}

#[test]
#[should_panic(expected = "a scenario id is defined twice")]
fn a_scenario_id_defined_twice_fails() {
    assert_one_test_per_scenario(&["a", "b"], &["a", "b", "a"]);
}

#[test]
fn a_creation_never_expects_no_operation() {
    for creation in git_scenarios::CREATION_SCENARIOS {
        let expected = SCENARIO_IDS.iter().find(|(id, _)| *id == creation.id).map(|(_, e)| *e);
        assert_ne!(
            expected,
            Some(compare::Expect::NoOp),
            "{} always writes or refuses",
            creation.id
        );
    }
}

/// Every `jj-*` crate in Cargo.lock is pinned exactly to its locked version in
/// `[workspace.dependencies]` and is a direct dependency of this crate, so no `cargo update` moves
/// one off the jj-lib pin the oracle's CLI is built at.
#[test]
fn every_jj_crate_in_the_lock_is_pinned_exactly() {
    let parity = Path::new(env!("CARGO_MANIFEST_DIR"));
    let root = parity.join("..").join("..");
    let read = |path: &Path| std::fs::read_to_string(path).unwrap_or_else(|err| panic!("{}: {err}", path.display()));
    let workspace = read(&root.join("Cargo.toml"));
    let manifest = read(&parity.join("Cargo.toml"));
    let locked = jj_crates_in_lock(&read(&root.join("Cargo.lock")));
    assert!(
        locked.iter().any(|(name, _)| name == "jj-lib"),
        "Cargo.lock lists jj-lib"
    );
    for (name, version) in &locked {
        let entry = format!("{name} = ");
        let pinned = workspace
            .lines()
            .filter(|line| line.starts_with(&entry))
            .any(|line| line.contains(&format!("\"={version}\"")));
        assert!(
            pinned,
            "{name} is not pinned \"={version}\" in [workspace.dependencies]"
        );
        let direct = manifest
            .lines()
            .filter(|line| line.starts_with(&entry))
            .any(|line| line.contains("workspace = true"));
        assert!(direct, "{name} is not a direct dependency of zanshin-parity");
    }
}

/// `(name, version)` of every `jj-*` package in a Cargo.lock.
fn jj_crates_in_lock(lock: &str) -> Vec<(String, String)> {
    lock.split("[[package]]")
        .filter_map(|block| {
            let field = |key: &str| {
                block.lines().find_map(|line| {
                    line.strip_prefix(key)?
                        .strip_prefix(" = \"")?
                        .strip_suffix('"')
                        .map(str::to_owned)
                })
            };
            let name = field("name")?;
            name.starts_with("jj-")
                .then(|| (name, field("version").expect("a locked package has a version")))
        })
        .collect()
}

#[test]
fn ledger_names_only_known_scenarios_and_aspects() {
    let ids: BTreeSet<&str> = defined_id_list().into_iter().collect();
    let aspects: BTreeSet<&str> = state::STATE_ASPECTS
        .iter()
        .chain(compare::OUTCOME_ASPECTS)
        .copied()
        .collect();
    for expected in ledger::LEDGER {
        assert!(
            ids.contains(expected.scenario),
            "ledger names unknown scenario {}",
            expected.scenario
        );
        assert!(
            aspects.contains(expected.aspect),
            "ledger names unknown aspect {}",
            expected.aspect
        );
    }
}

/// A ledgered aspect that still diverges, but with other values than the ledger pins, must
/// fail: otherwise a wrong fix or a fresh regression in that aspect would pass as "expected".
#[test]
#[should_panic(expected = "CHANGED warnings")]
fn a_ledgered_aspect_with_other_values_fails() {
    let found = [compare::Divergence {
        aspect: "warnings".to_owned(),
        zanshin: "a different Zanshin value".to_owned(),
        cli: "a different CLI value".to_owned(),
    }];
    ledger::assert_matches_ledger("convert_import_unresolvable_immutable", &found);
}

#[test]
fn identical_cli_built_repos_capture_equal() {
    test_helpers::pin_test_env();
    let (_a, a) = driver::fresh_repo(&["git", "init"], &[scenarios::BASE]);
    let (_b, b) = driver::fresh_repo(&["git", "init"], &[scenarios::BASE]);
    let found = compare::compare(&state::capture(&a, None).aspects, &state::capture(&b, None).aspects);
    assert!(
        found.is_empty(),
        "{:?}",
        found.iter().map(|d| &d.aspect).collect::<Vec<_>>()
    );
}

#[test]
fn a_description_difference_shows_in_descriptions_without_ids() {
    test_helpers::pin_test_env();
    let (_a, a) = driver::fresh_repo(&["git", "init"], &[scenarios::BASE]);
    let (_b, b) = driver::fresh_repo(&["git", "init"], &[scenarios::BASE]);
    let before_a = state::capture(&a, None);
    let before_b = state::capture(&b, None);
    driver::jj(&a, &["describe", "-m", "C one"]).ok();
    driver::jj(&b, &["describe", "-m", "C two"]).ok();
    let found = compare::compare(
        &state::capture(&a, Some(&before_a)).aspects,
        &state::capture(&b, Some(&before_b)).aspects,
    );
    // The label is the description's first line, so other aspects differ by label text too;
    // what matters is that `descriptions` is among them and no aspect leaks a commit id.
    assert!(found.iter().any(|d| d.aspect == "descriptions"));
    let has_commit_id = |s: &str| s.split(|c: char| !c.is_ascii_hexdigit()).any(|t| t.len() == 40);
    assert!(found
        .iter()
        .all(|d| !has_commit_id(&d.zanshin) && !has_commit_id(&d.cli)));
}

/// Two repos built by `steps` (after `workspace add ../ws2`), then `jj util snapshot` run in
/// `snapshot_in` (relative to the root) of the second only: the divergences found.
fn snapshot_one_workspace(steps: &[driver::Step], snapshot_in: &str) -> Vec<compare::Divergence> {
    let add: &[driver::Step] = &[driver::Step::Jj(&["workspace", "add", "../ws2"])];
    let (_a, a) = driver::fresh_repo(&["git", "init", "--no-colocate"], &[scenarios::BASE, add, steps]);
    let (_b, b) = driver::fresh_repo(&["git", "init", "--no-colocate"], &[scenarios::BASE, add, steps]);
    let before_a = state::capture(&a, None);
    let before_b = state::capture(&b, None);
    driver::jj(&b.join(snapshot_in), &["util", "snapshot"]).ok();
    compare::compare(
        &state::capture(&a, Some(&before_a)).aspects,
        &state::capture(&b, Some(&before_b)).aspects,
    )
}

/// The divergences as `(aspect, zanshin side, cli side)`.
fn divergence_values(found: &[compare::Divergence]) -> Vec<(&str, &str, &str)> {
    found
        .iter()
        .map(|d| (d.aspect.as_str(), d.zanshin.as_str(), d.cli.as_str()))
        .collect()
}

/// `jj util snapshot` in `../ws2` records ws2's working copy at the head without writing an
/// operation: the only difference is the second workspace's working-copy operation.
#[test]
fn a_second_workspace_s_working_copy_operation_shows() {
    test_helpers::pin_test_env();
    let found = snapshot_one_workspace(&[driver::Step::Jj(&["describe", "-m", "moved on"])], "../ws2");
    assert_eq!(
        divergence_values(&found),
        [(
            "working-copy operation",
            "default=head  ws2=op:before~1",
            "default=head  ws2=head"
        )]
    );
}

/// The same for a third workspace `../ws3` (described, so its `@` and ws2's get distinct labels).
#[test]
fn a_third_workspace_s_working_copy_operation_shows() {
    test_helpers::pin_test_env();
    let found = snapshot_one_workspace(
        &[
            driver::Step::Jj(&["workspace", "add", "../ws3", "-m", "W3"]),
            driver::Step::Jj(&["describe", "-m", "moved on"]),
        ],
        "../ws3",
    );
    assert_eq!(
        divergence_values(&found),
        [(
            "working-copy operation",
            "default=head  ws2=op:before~3  ws3=op:before~1",
            "default=head  ws2=op:before~3  ws3=head"
        )]
    );
}

/// A `ws2` beside the repo that is a repo of its own — as beside a creation target, in the shared
/// temp dir — is not one of this repo's workspaces.
#[test]
fn a_foreign_ws2_beside_the_repo_is_not_read() {
    test_helpers::pin_test_env();
    let (_dir, root) = driver::fresh_repo(&["git", "init"], &[scenarios::BASE]);
    let ws2 = root.join("..").join("ws2");
    std::fs::create_dir(&ws2).expect("ws2 dir");
    driver::jj(&ws2, &["git", "init"]).ok();
    assert_eq!(
        state::capture(&root, None).aspects["working-copy operation"],
        "default=head"
    );
}

/// `ws2` moved the head on; `jj util snapshot` in the root records the default workspace's
/// working copy at the head: the only difference is the default workspace's entry.
#[test]
fn the_default_workspace_s_working_copy_operation_shows() {
    test_helpers::pin_test_env();
    let found = snapshot_one_workspace(&[driver::Step::JjAt("../ws2", &["describe", "-m", "moved on"])], ".");
    assert_eq!(
        divergence_values(&found),
        [(
            "working-copy operation",
            "default=op:before~3  ws2=head",
            "default=head  ws2=head"
        )]
    );
}

#[test]
fn every_captured_aspect_is_listed() {
    test_helpers::pin_test_env();
    let (_a, a) = driver::fresh_repo(&["git", "init"], &[scenarios::BASE]);
    let keys: BTreeSet<_> = state::capture(&a, None).aspects.into_keys().collect();
    assert_eq!(keys, state::STATE_ASPECTS.iter().copied().collect());
}

#[test]
fn pinned_jj_builds_a_repo_zanshin_opens() {
    test_helpers::pin_test_env();
    let (_dir, root) = driver::fresh_repo(&["git", "init"], &[]);
    zanshin_jj::Repo::open(&root).expect("Zanshin opens a repo the pinned jj created");
}

#[test]
fn pinned_jj_keeps_its_secure_config_in_the_test_xdg_dir() {
    test_helpers::pin_test_env();
    // WHY the config write: a plain `jj git init` without a remote writes no repo config, so it
    // creates no secure config entry at all; the first `config set --repo` does.
    let (_dir, root) = driver::fresh_repo(
        &["git", "init"],
        &[&[driver::Step::Jj(&[
            "config",
            "set",
            "--repo",
            "ui.conflict-marker-style",
            "git",
        ])]],
    );
    let id = std::fs::read_to_string(root.join(".jj/repo/config-id")).expect("config-id");
    let xdg = std::env::var_os("XDG_CONFIG_HOME").expect("pinned by pin_test_env");
    assert!(
        Path::new(&xdg).join("jj/repos").join(id.trim()).is_dir(),
        "the CLI's secure per-repo config must land in the test's XDG_CONFIG_HOME"
    );
}

#[test]
fn pinned_jj_command_carries_the_hermetic_env() {
    test_helpers::pin_test_env();
    let command = driver::command(Path::new("/"), &["log"]);
    let envs: BTreeMap<_, _> = command.get_envs().collect();
    let get = |name: &str| envs.get(OsStr::new(name)).copied().flatten();
    assert_eq!(get("LLVM_PROFILE_FILE"), Some(OsStr::new("/dev/null")));
    assert_eq!(get("XDG_CONFIG_HOME"), std::env::var_os("XDG_CONFIG_HOME").as_deref());
    for (name, value) in test_helpers::TEST_ENV {
        assert_eq!(get(name), Some(OsStr::new(value)), "{name}");
    }
    for name in test_helpers::UNSET_ENV {
        assert_eq!(envs.get(OsStr::new(name)), Some(&None), "{name} is removed");
    }
}
