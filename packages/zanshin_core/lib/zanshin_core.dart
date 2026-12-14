// SPDX-License-Identifier: MIT

/// Public API of the Zanshin Rust↔Dart bridge.
///
/// The app (and any other consumer) imports `package:zanshin_core/zanshin_core.dart`
/// rather than reaching into `src/` directly. Internal files stay under `src/`.
library;

export 'src/environment/login_shell_environment_result.dart'
    show LoginShellEnvironmentResult, adoptLoginShellEnvironment, adoptedLoginShellEnvironment;
export 'src/ffi/bookmark.dart' show Bookmark, BookmarkKind, BookmarkSortKey, LocalBookmark, RefDistance, RemoteBookmark;
export 'src/ffi/change.dart' show Change, ConflictState, Signature;
export 'src/ffi/commit_content.dart' show CommitContent;
export 'src/ffi/commit_views.dart' show ChangeIdRef, CommitIdRef, RevisionRef, ShowEntry;
export 'src/ffi/config.dart'
    show
        ConfigEntry,
        ConfigFileTarget,
        ConfigFileText,
        ConfigFileWriteResult,
        ConfigGcFailure,
        ConfigGcKind,
        ConfigGcResult,
        ConfigGetResult,
        ConfigScope,
        ConfigScopeTarget,
        ConfigSetResult,
        ConfigTarget,
        ConfigUnsetResult,
        ConfigValueSource,
        MissingRepoConfig,
        WorkingCopyAuthor;
export 'src/ffi/config_fault.dart' show ConfigFault, TemplateFault;
export 'src/ffi/diagnostics.dart' show Diagnostics, GetDiagnostics, ZanshinDiagnosticsModule;
export 'src/ffi/diff.dart' show Diff, DiffWhitespace, FileDiff, Hunk, HunkLine, HunkLineKind, Segment, SegmentKind;
export 'src/ffi/drop_actions.dart'
    show
        ActionOutcome,
        ActionRefusal,
        ActionStatus,
        BookmarkDropSource,
        ChangeActions,
        ChangeDropSource,
        DropAction,
        DropActions,
        DropLocation,
        DropSource,
        DropVerb,
        SelectionDropSource;
export 'src/ffi/file.dart' show FileEntry, FileSearchBinary;
export 'src/ffi/file_ops.dart'
    show FileNotAutoTracked, FileTooLarge, SnapshotStats, UntrackResult, UntrackedPath, UntrackedReason;
export 'src/ffi/git.dart'
    show GitColocationResult, GitColocationStatus, GitExportFailure, GitRefUpdate, GitRefUpdateKind;
export 'src/ffi/git_fetch_result.dart'
    show
        AllFetchRemotes,
        DefaultFetchRefs,
        DefaultFetchRemotes,
        FetchRefs,
        FetchRemotes,
        GitFetchResult,
        NamedFetchRemotes,
        PatternFetchRefs,
        TrackedFetchRefs;
export 'src/ffi/git_push_result.dart'
    show
        GitPushResult,
        PushActionKind,
        PushCommitRejection,
        PushCreatedBookmark,
        PushFailure,
        PushFailureKind,
        PushPath,
        PushRef,
        PushRefKind,
        PushRefName,
        PushRefStatus,
        PushRefusal,
        PushRefusalKind,
        PushRejectReason,
        PushRemote,
        PushSignPlan,
        PushSigning,
        PushUntracked,
        UnsignedCommit;
export 'src/ffi/graph_topology_view.dart' show GraphTopologyView, TopologyRef, TopologyRefKind, defaultGraphAnchors;
export 'src/ffi/ignore.dart' show IgnoreChoice, IgnoreMatch, IgnoreOptions, IgnorePlace, IgnoreTarget;
export 'src/ffi/log_defaults.dart' show LogDefaults;
export 'src/ffi/log_forwarder.dart' show forwardLogRecord, initLogForwarding;
export 'src/ffi/metaedit_duplicate_fix.dart' show FixResult, FixToolStderr;
export 'src/ffi/movement_targets.dart' show MovementDirection, MovementTarget, MovementTargets;
export 'src/ffi/mutation_result.dart' show AbsorbResult, MutationResult, SkippedPath;
export 'src/ffi/operation.dart'
    show
        OpAbandonResult,
        OpChangedCommit,
        OpCommitsDiff,
        OpDiff,
        OpDiffResult,
        OpIntegrateResult,
        OpRefChange,
        OpRefTarget,
        OpRemoteRefChange,
        OpShow,
        OpWorkingCopyChange,
        Operation,
        OperationTag,
        RestoreWhat;
export 'src/ffi/precondition.dart' show FinishFacts, Precondition;
export 'src/ffi/rebase.dart'
    show AbandonAction, ArrangeAction, KeepAction, SimplifyParentsResult, SwapDownAction, SwapUpAction;
export 'src/ffi/remote.dart' show Remote, RemoteRefChange, RemoteRefChangeKind, RemoteRefKind;
export 'src/ffi/repo.dart' show ObjectHash;
export 'src/ffi/repo_detect_result.dart' show RepoDetectResult, RepoKind;
export 'src/ffi/resolve_list.dart'
    show ConflictHunk, ConflictedFile, ResolveFiles, ResolveList, ResolveOurs, ResolveTheirs, ResolveTool, ResolvedFile;
export 'src/ffi/revset_search.dart'
    show FoundChange, FoundChanges, RevsetCount, RevsetCounts, RevsetErrorDetail, RevsetErrorKind, RevsetSpan;
export 'src/ffi/selected_tree.dart'
    show FileSelection, HunkKey, SelectTreeVerb, SelectedTree, SourceTree, TreeSelection;
export 'src/ffi/squash_split.dart' show SplitResult, SquashPlan;
export 'src/ffi/tag.dart' show LocalTag, RemoteTag, Tag, TagKind;
export 'src/ffi/working_copy_status.dart' show FileChange, FileChangeKind, WorkingCopyStatus;
export 'src/ffi/workspace.dart'
    show
        CheckoutStats,
        SparseInheritance,
        StaleRecovery,
        StaleRecoveryOutcome,
        WorkspaceAddResult,
        WorkspaceRemoveResult,
        WorkspaceRootResult;
export 'src/ffi/zanshin_version.dart' show zanshinFfiVersion;
export 'src/ffi/zanshin_warning.dart' show WarnedList, ZanshinWarning, ZanshinWarningCode;
export 'src/graph_layout/graph_grid_view.dart' show GraphGridView;
export 'src/graph_layout/layout_mode.dart' show LayoutContractException, LayoutMode, defaultLayoutMode;
export 'src/graph_layout/route_classes.dart'
    show RouteBridges, RouteClasses, RouteGeometry, RouteMetrics, routeSyncNodeLimit;
export 'src/revset_text.dart'
    show
        RevsetPathPattern,
        RevsetTextPattern,
        authorRevset,
        committerRevset,
        descriptionRevset,
        filesRevset,
        mineRevset,
        revsetGroup,
        revsetJoin,
        revsetNot,
        revsetSpanUtf16,
        revsetStringLiteral,
        subjectRevset;
export 'src/worker/network_operation.dart' show NetworkCancel, NetworkOperation;
export 'src/worker/repo_event.dart'
    show OpHeadsChangedEvent, ProgressEvent, RepoEvent, WatchErrorEvent, WorkingCopyHeartbeatEvent;
export 'src/worker/repo_handle.dart' show CreatedRepoHandle, OpenedRepoHandle, RepoHandle, RepoHandleClosedError;
export 'src/worker/worker_response.dart' show ZanshinFfiException;
export 'src/worker/zanshin_worker.dart' show ZanshinWorker;
