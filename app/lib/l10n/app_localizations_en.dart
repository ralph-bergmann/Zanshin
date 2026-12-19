// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get bootFailed => 'Zanshin could not start.';

  @override
  String get bootLoadingSettings => 'Loading settings…';

  @override
  String get bootReadingShell => 'Reading the shell environment…';

  @override
  String get bootStarting => 'Starting Zanshin…';

  @override
  String get splashTagline => 'JUJUTSU CLIENT';

  @override
  String versionBuild(String version, String build) {
    return '$version · Build $build';
  }

  @override
  String jjLibVersion(String version) {
    return 'jj-lib $version';
  }

  @override
  String get projectsTitle => 'Projects';

  @override
  String get projectsSettingsTooltip => 'Settings — ⌘, (the tab shown last)';

  @override
  String get settingsEllipsis => 'Settings…';

  @override
  String get projectsSearchPlaceholder => 'Search projects, paths…';

  @override
  String get projectsAddDirectory => 'Add folder';

  @override
  String get projectsAddPrompt => 'Add';

  @override
  String get projectsClone => 'Clone…';

  @override
  String get projectsNewGroup => 'New group';

  @override
  String projectsPathMissing(String path) {
    return '$path does not exist.';
  }

  @override
  String get projectsConversionFailed => 'Conversion failed';

  @override
  String get projectsInitFailed => 'Creating a repository failed';

  @override
  String get projectsCloneFailed => 'Clone failed';

  @override
  String projectsOpenFailed(String name) {
    return 'Could not open $name';
  }

  @override
  String get projectsFailureOk => 'OK';

  @override
  String projectsConverted(String name) {
    return 'Converted $name';
  }

  @override
  String projectsCreated(String name) {
    return 'Created a repository in $name';
  }

  @override
  String projectsCloned(String name) {
    return 'Cloned $name';
  }

  @override
  String deleteGroupTitle(String name) {
    return 'Delete the group $name?';
  }

  @override
  String get deleteGroup => 'Delete group';

  @override
  String get deleteGroupBody => 'Its projects and groups take its place; nothing leaves the list.';

  @override
  String removeProjectTitle(String name) {
    return 'Remove $name from the list?';
  }

  @override
  String get removeProjectConfirm => 'Remove';

  @override
  String removeProjectBody(String path) {
    return '$path stays on disk; only the list forgets it.';
  }

  @override
  String projectsCloseCloneBody(String url, String folder) {
    return '$url into $folder';
  }

  @override
  String get cloneUrl => 'Repository URL';

  @override
  String get cloneDestination => 'Destination';

  @override
  String get cloneChoose => 'Choose…';

  @override
  String get cloneChoosePrompt => 'Choose';

  @override
  String get cloneCancel => 'Cancel';

  @override
  String get cloneProgress => 'Cloning';

  @override
  String get cloneSubmit => 'Clone';

  @override
  String convertTitle(String name) {
    return 'Convert $name to a jj repository?';
  }

  @override
  String get convertConfirm => 'Convert';

  @override
  String convertBody(String path) {
    return '$path stays a Git repository; jj joins it and shares its working copy.';
  }

  @override
  String convertBodyInside(String inside, String path) {
    return '$inside lies inside the Git repository at $path. It stays a Git repository; jj joins it and shares its working copy.';
  }

  @override
  String initTitle(String name) {
    return 'Create a jj repository in $name?';
  }

  @override
  String get initConfirm => 'Create';

  @override
  String initBody(String path) {
    return '$path becomes a jj repository, its Git store inside .jj.';
  }

  @override
  String enclosingTitle(String name) {
    return 'Add the enclosing repository $name?';
  }

  @override
  String get enclosingConfirm => 'Add';

  @override
  String enclosingBody(String inside, String path) {
    return '$inside lies inside the jj repository at $path.';
  }

  @override
  String get identityCaption => 'Identity';

  @override
  String get setIdentity => 'Set identity…';

  @override
  String get dropToAddDirectory => 'Drop to add folder';

  @override
  String get treeLabel => 'Projects';

  @override
  String get treeEmpty => 'No projects yet. Add a folder or drop one here.';

  @override
  String treeNoResults(String query) {
    return 'No projects match “$query”';
  }

  @override
  String get treeDropHint => 'Drop between rows or on a group';

  @override
  String get treeTopLevel => 'To the top level';

  @override
  String treeInto(String name) {
    return 'Into $name';
  }

  @override
  String get renameGroup => 'Rename group';

  @override
  String get groupNamePlaceholder => 'Group name';

  @override
  String groupCount(int projects, int groups) {
    String _temp0 = intl.Intl.pluralLogic(
      groups,
      locale: localeName,
      other: ' · $groups groups',
      one: ' · 1 group',
      zero: '',
    );
    return '$projects$_temp0';
  }

  @override
  String get projectOpen => 'open';

  @override
  String get menuOpen => 'Open';

  @override
  String get menuRevealInFinder => 'Reveal in Finder';

  @override
  String get menuRemoveFromList => 'Remove from list';

  @override
  String get menuRename => 'Rename…';

  @override
  String get menuMoveToGroup => 'Move to group';

  @override
  String get menuTopLevel => 'Top level';

  @override
  String get menuNewGroup => 'New group…';

  @override
  String get moreTooltip => 'More…';

  @override
  String get moreLabel => 'More';

  @override
  String get statusClean => 'clean';

  @override
  String get statusDirty => 'uncommitted changes';

  @override
  String get statusConflict => 'conflict';

  @override
  String get statusMissing => 'path missing';

  @override
  String get statusStale => 'working copy is stale';

  @override
  String get statusAhead => 'ahead of remote';

  @override
  String get statusBehind => 'behind remote';

  @override
  String get statusDiverged => 'diverged';

  @override
  String get statusSyncing => 'fetching or pushing';

  @override
  String get lastOpenedNow => 'now';

  @override
  String lastOpenedMinutes(int n) {
    return '${n}m ago';
  }

  @override
  String lastOpenedHours(int n) {
    return '${n}h ago';
  }

  @override
  String get lastOpenedYesterday => 'yesterday';

  @override
  String lastOpenedDays(int n) {
    return '${n}d ago';
  }

  @override
  String lastOpenedWeeks(int n) {
    return '${n}w ago';
  }

  @override
  String lastOpenedMonths(int n) {
    return '${n}mo ago';
  }

  @override
  String lastOpenedYears(int n) {
    return '${n}y ago';
  }

  @override
  String get capsuleRecent => 'Recent';

  @override
  String get capsuleAllProjects => 'All Projects…';

  @override
  String get capsuleProjectSettings => 'Project Settings…';

  @override
  String get capsuleMenuLabel => 'Project';

  @override
  String get railLabel => 'Panels';

  @override
  String get topBarView => 'View';

  @override
  String get panelWidth => 'Panel width';

  @override
  String get panelClose => 'Close';

  @override
  String get notificationsTitle => 'Notifications';

  @override
  String get notificationsClear => 'Clear';

  @override
  String get notificationsShowMore => 'Show more';

  @override
  String get notificationsShowLess => 'Show less';

  @override
  String notificationsTimes(int count) {
    return 'Happened $count times';
  }

  @override
  String notificationsTimesShort(int count) {
    return '$count×';
  }

  @override
  String notificationsMore(int count) {
    return '+$count more';
  }

  @override
  String notificationsMoreNames(int count) {
    return '… and $count more';
  }

  @override
  String get notificationsNames => 'Changed bookmarks and tags';

  @override
  String get notificationsEmpty =>
      'No messages yet. Short messages that pop up while you work are kept here until you quit Zanshin.';

  @override
  String get graphLoadFailed => 'The graph could not be loaded';

  @override
  String get graphSettingBroken => 'A setting in your jj config is broken';

  @override
  String graphTemplateFault(String setting) {
    return 'jj can’t read $setting, so it refuses every command in this repository. Your changes are safe.';
  }

  @override
  String get graphFileBroken => 'A jj config file is broken';

  @override
  String get graphFileFault =>
      'jj can’t read this file, so it refuses every command in this repository. Your changes are safe.';

  @override
  String graphSettingFault(String setting) {
    return 'jj can’t use the setting $setting.';
  }

  @override
  String get graphSearchFails => 'This search fails';

  @override
  String get graphEditSearch => 'Edit search';

  @override
  String get jjDiagram => 'Diagram';

  @override
  String get openConfigFile => 'Open config file';

  @override
  String get graphReloadTooltip =>
      'Reads the project and the graph again and asks the remotes what changed there. Downloads nothing.';

  @override
  String get graphRetry => 'Retry';

  @override
  String get graphEmpty => 'No changes match this revset.';

  @override
  String get graphMinimap => 'Minimap';

  @override
  String get staleTitle => 'Working copy is stale';

  @override
  String get outOfDateTitle => 'The graph may be out of date';

  @override
  String get outOfDateDetail => 'live updates missed a change';

  @override
  String get outOfDateReload => 'Reload';

  @override
  String get staleUpdate => 'Update working copy';

  @override
  String staleCopy(String command) {
    return 'Copy — $command';
  }

  @override
  String get dayToday => 'Today';

  @override
  String get dayYesterday => 'Yesterday';

  @override
  String get relativeNow => 'now';

  @override
  String relativeMinutes(int n) {
    return '${n}m';
  }

  @override
  String relativeHours(int n) {
    return '${n}h';
  }

  @override
  String relativeDays(int n) {
    return '${n}d';
  }

  @override
  String spokenMinutesAgo(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n minutes ago',
      one: '1 minute ago',
    );
    return '$_temp0';
  }

  @override
  String spokenHoursAgo(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n hours ago',
      one: '1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String spokenDaysAgo(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n days ago',
      one: '1 day ago',
    );
    return '$_temp0';
  }

  @override
  String spokenWeeksAgo(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n weeks ago',
      one: '1 week ago',
    );
    return '$_temp0';
  }

  @override
  String spokenMonthsAgo(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n months ago',
      one: '1 month ago',
    );
    return '$_temp0';
  }

  @override
  String spokenYearsAgo(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n years ago',
      one: '1 year ago',
    );
    return '$_temp0';
  }

  @override
  String get cardWorkingCopy => 'Working copy';

  @override
  String cardWorkingCopyOf(String name) {
    return 'Working copy of $name';
  }

  @override
  String cardOtherWorkingCopy(String names) {
    return 'working copy of $names';
  }

  @override
  String get cardImmutable => 'Immutable';

  @override
  String get cardNoDescription => 'no description';

  @override
  String get cardEmpty => 'empty';

  @override
  String get cardConflict => 'conflict';

  @override
  String get cardMerge => 'merge';

  @override
  String get cardHidden => 'hidden';

  @override
  String get cardDivergent => 'divergent';

  @override
  String get cardActions => 'Actions';

  @override
  String get cardAddBookmark => 'Create or move a bookmark here';

  @override
  String get cardAddTag => 'Create or move a tag here';

  @override
  String cardBookmarks(String names) {
    return 'Bookmarks: $names';
  }

  @override
  String get cardShowMenu => 'Show menu';

  @override
  String cardTags(String names) {
    return 'Tags: $names';
  }

  @override
  String get peekImmutable => 'Immutable';

  @override
  String peekImmutableReason(String label, String reason) {
    return '$label · $reason';
  }

  @override
  String get peekHintMutable => 'Click: select · Double-click: jj edit';

  @override
  String get peekHintImmutable => 'Click: select';

  @override
  String get peekHintWorkingCopy => 'Working copy (@) · Click: select';

  @override
  String get atPillLabel => 'Working copy';

  @override
  String get atPillTooltip => 'Scroll to the working copy';

  @override
  String atPillSemantics(String direction) {
    String _temp0 = intl.Intl.selectLogic(
      direction,
      {
        'up': 'Working copy, above',
        'down': 'Working copy, below',
        'left': 'Working copy, left',
        'other': 'Working copy, right',
      },
    );
    return '$_temp0';
  }

  @override
  String graphCountFiltered(String shown, int total) {
    final intl.NumberFormat totalNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '$shown of $totalString';
  }

  @override
  String graphCountAll(int count, String number) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$number changes',
      one: '$number change',
    );
    return '$_temp0';
  }

  @override
  String graphCountTooltip(int shown, int total) {
    final intl.NumberFormat shownNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String shownString = shownNumberFormat.format(shown);
    final intl.NumberFormat totalNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '$shownString of $totalString changes shown',
      one: '$shownString of 1 change shown',
    );
    return '$_temp0';
  }

  @override
  String get graphViewOptions => 'View options';

  @override
  String get graphViewTitle => 'View options';

  @override
  String get graphLayout => 'Layout';

  @override
  String get graphLayoutFree => 'Free';

  @override
  String get graphLayoutFreeTooltip => 'Rows follow commit time';

  @override
  String get graphLayoutCompact => 'Compact';

  @override
  String get graphLayoutCompactTooltip => 'Rows = dependency depth';

  @override
  String get graphDetailedCards => 'Detailed cards';

  @override
  String get graphGroupStacks => 'Group stacks';

  @override
  String get graphGroupStacksTooltip => 'Collapse linear runs of changes into one stack card';

  @override
  String stackLabel(int n, String subject, String range) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n changes',
      one: '1 change',
    );
    return '$_temp0, $subject, $range';
  }

  @override
  String stackExpandHint(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'Click to expand $n changes',
      one: 'Click to expand 1 change',
    );
    return '$_temp0';
  }

  @override
  String stackCollapseTooltip(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'Collapse $n changes into a stack',
      one: 'Collapse 1 change into a stack',
    );
    return '$_temp0';
  }

  @override
  String get gapElided => 'elided';

  @override
  String get gapTitleIndirect => 'Commits elided between these changes';

  @override
  String get gapTitleHiddenMerge => 'An elided merge sits below this change';

  @override
  String get gapTitleMissing => 'History continues outside this revset';

  @override
  String get gapHiddenCommits => 'Elided commits';

  @override
  String get gapOlderHistory => 'Older history not shown';

  @override
  String get gapParentNotInRevset => 'parent, not in revset';

  @override
  String get gapDescIndirect =>
      'The dashed edge skips commits the revset doesn’t include and links to the nearest visible ancestor.';

  @override
  String get gapDescHiddenMerge =>
      'The only parent is elided and is itself a merge, so the gap leads to two visible ancestors.';

  @override
  String get gapDescMissing => 'No ancestor reached through this parent is part of the current revset.';

  @override
  String gapShowIn(String revset) {
    return 'Show in $revset';
  }

  @override
  String get gapShowInHint => 'switches revset · centers here';

  @override
  String gapCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n gaps',
      one: '1 gap',
    );
    return '$_temp0';
  }

  @override
  String get gapLegendTitle => 'This revset leaves out part of the history';

  @override
  String get gapLegendSolid => 'Solid';

  @override
  String get gapLegendSolidText => 'direct parent';

  @override
  String get gapLegendDashed => 'Dashed';

  @override
  String get gapLegendDashedText => 'commits in between are elided';

  @override
  String get gapLegendEnd => 'End';

  @override
  String get gapLegendEndText => 'older history isn’t in the revset';

  @override
  String gapLegendTimes(int n) {
    return '$n×';
  }

  @override
  String get gapLegendNote => 'Stacks never span a gap. Hover a marker for details.';

  @override
  String gapLegendShow(String revset) {
    return 'Show $revset';
  }

  @override
  String get graphCardWidth => 'Card width';

  @override
  String get graphCardWidthUnit => 'px';

  @override
  String get graphMoreSettings => 'Appearance, diffs and more';

  @override
  String get graphSearchLabel => 'Search the graph';

  @override
  String get graphSearchMenu => 'Search menu';

  @override
  String get graphSearchSuggestions => 'Suggestions';

  @override
  String get graphSearchPlaceholder => 'Search changes, bookmarks, tags, authors, files…';

  @override
  String get graphSearchPlaceholderShort => 'Search…';

  @override
  String graphSearchScope(String scope) {
    String _temp0 = intl.Intl.selectLogic(
      scope,
      {
        'change': 'Change',
        'bookmark': 'Bookmark',
        'tag': 'Tag',
        'author': 'Author',
        'file': 'File',
        'description': 'Description',
        'other': 'Any',
      },
    );
    return '$_temp0';
  }

  @override
  String graphSearchScopePlural(String scope) {
    String _temp0 = intl.Intl.selectLogic(
      scope,
      {
        'change': 'changes',
        'bookmark': 'bookmarks',
        'tag': 'tags',
        'author': 'authors',
        'file': 'files',
        'description': 'descriptions',
        'other': 'results',
      },
    );
    return '$_temp0';
  }

  @override
  String graphSearchScopeGroup(String scope) {
    String _temp0 = intl.Intl.selectLogic(
      scope,
      {
        'change': 'Changes',
        'bookmark': 'Bookmarks',
        'tag': 'Tags',
        'author': 'Authors',
        'file': 'Files',
        'description': 'Descriptions',
        'other': 'Results',
      },
    );
    return '$_temp0';
  }

  @override
  String graphSearchScopePlaceholder(String scope) {
    String _temp0 = intl.Intl.selectLogic(
      scope,
      {
        'change': 'Change ID, commit ID or description',
        'bookmark': 'Bookmark name',
        'tag': 'Tag name',
        'author': 'Author name',
        'file': 'Path, folder or glob',
        'description': 'Text in descriptions',
        'other': 'Search changes, bookmarks, tags, authors, files…',
      },
    );
    return '$_temp0';
  }

  @override
  String graphSearchScopePlaceholderShort(String scope) {
    String _temp0 = intl.Intl.selectLogic(
      scope,
      {
        'change': 'Change or commit ID',
        'bookmark': 'Bookmark name',
        'tag': 'Tag name',
        'author': 'Author name',
        'file': 'Path or glob',
        'description': 'Text',
        'other': 'Search…',
      },
    );
    return '$_temp0';
  }

  @override
  String get graphSearchChangeDetail => 'change ID · commit ID · description';

  @override
  String get graphSearchBookmarkDetail => 'name';

  @override
  String get graphSearchTagDetail => 'name';

  @override
  String get graphSearchUntracked => 'untracked';

  @override
  String graphSearchBackToDefault(String name) {
    return 'Back to the default configuration — $name';
  }

  @override
  String get graphSearchClear => 'Clear';

  @override
  String get graphSearchDefaultTag => 'Default';

  @override
  String get graphSearchLogDetail => 'Your mutable changes plus trunk context';

  @override
  String get graphSearchAllDetail => 'Every visible commit, incl. immutable history';

  @override
  String get graphSearchGoTo => 'Go to';

  @override
  String get graphSearchGoToHint => 'selects a change · graph stays';

  @override
  String get graphSearchFilterBy => 'Filter by';

  @override
  String get graphSearchFilterByHint => 'redraws the graph';

  @override
  String get graphSearchEditConfigurations => 'Edit Configurations…';

  @override
  String graphSearchBroken(String message) {
    return 'Fails: $message';
  }

  @override
  String get graphSearchRecent => 'Recent';

  @override
  String graphSearchRecentIn(String scope) {
    return 'Recent $scope';
  }

  @override
  String graphSearchMore(int count, String scope) {
    return '$count more in $scope';
  }

  @override
  String graphSearchFallback(String scope, String query) {
    String _temp0 = intl.Intl.selectLogic(
      scope,
      {
        'change': 'change',
        'bookmark': 'bookmark',
        'tag': 'tag',
        'author': 'author',
        'file': 'file',
        'description': 'description',
        'other': 'any',
      },
    );
    return 'No $_temp0 matches “$query” — found elsewhere:';
  }

  @override
  String graphSearchNothing(String query) {
    return 'Nothing matches “$query”.';
  }

  @override
  String graphSearchNothingAnywhere(String query) {
    return 'Nothing matches “$query” — in any scope.';
  }

  @override
  String get graphSearchNotInView => 'not in the graph';

  @override
  String get graphSearchYou => 'you';

  @override
  String graphSearchAuthorsContaining(String value) {
    return 'Authors containing $value';
  }

  @override
  String graphSearchDescriptionsContaining(String value) {
    return 'Descriptions containing $value';
  }

  @override
  String graphSearchQuoted(String value) {
    return '“$value”';
  }

  @override
  String graphSearchCount(int count, String number) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$number changes',
      one: '1 change',
    );
    return '$_temp0';
  }

  @override
  String graphSearchCountCapped(String number) {
    return '$number+ changes';
  }

  @override
  String graphSearchNarrows(String scope) {
    return 'Narrows the search to $scope';
  }

  @override
  String get graphSearchSelects => 'Selects the change — the graph stays as it is';

  @override
  String graphSearchSwitches(String all) {
    return 'Not in the graph — switches to $all and selects it';
  }

  @override
  String get graphSearchKeyShow => 'Show';

  @override
  String get graphSearchKeySelect => 'Select';

  @override
  String get graphSearchKeyFilter => 'Filter';

  @override
  String graphSearchSearchIn(String scope) {
    return 'Search in: $scope';
  }

  @override
  String graphSearchShowing(String name) {
    return 'Showing $name';
  }

  @override
  String graphSearchDefault(String name) {
    return 'Default configuration: $name';
  }

  @override
  String get newChange => 'New change';

  @override
  String get newChangeTooltip => 'Starts an empty change on top of @.';

  @override
  String get inspectorLabel => 'Inspector';

  @override
  String get inspectorWidth => 'Inspector width';

  @override
  String get inspectorClose => 'Close (Esc)';

  @override
  String get inspectorCopyId => 'Click to copy';

  @override
  String get inspectorIdCopied => 'Copied';

  @override
  String get inspectorCopyIdHint => 'Copies the full ID';

  @override
  String get inspectorIdCopyFailed => 'Couldn’t copy. Select the ID to copy it.';

  @override
  String get inspectorFlagWorkingCopy => '@ Working copy';

  @override
  String get inspectorFlagImmutable => 'Immutable';

  @override
  String inspectorFlagImmutableReason(String reason) {
    return 'Immutable · $reason';
  }

  @override
  String get inspectorFlagEmpty => 'Empty';

  @override
  String get inspectorFlagMerge => 'Merge';

  @override
  String get inspectorFlagConflict => 'Conflict';

  @override
  String get inspectorDescribePlaceholder => 'Describe this change…';

  @override
  String get inspectorNoDescription => '(no description set)';

  @override
  String get inspectorDescribeHint => 'Describe';

  @override
  String get inspectorSummary => 'Subject';

  @override
  String get inspectorDetails => 'Details (optional)';

  @override
  String get inspectorCancel => 'Cancel';

  @override
  String get inspectorSave => 'Save';

  @override
  String inspectorParents(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'parents',
      one: 'parent',
    );
    return '$_temp0';
  }

  @override
  String inspectorParentAbsent(String id) {
    return 'Parent $id is not in the shown graph';
  }

  @override
  String inspectorParentLink(String id, String subject) {
    return 'Parent $id, $subject. Press to select it.';
  }

  @override
  String inspectorParentLinkBare(String id) {
    return 'Parent $id. Press to select it.';
  }

  @override
  String get inspectorParentCopy => 'Copy change ID';

  @override
  String get inspectorParentSelect => 'Select parent';

  @override
  String get parentDistanceUnderMinute => 'less than a minute earlier';

  @override
  String parentDistanceMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes earlier',
      one: '1 minute earlier',
    );
    return '$_temp0';
  }

  @override
  String parentDistanceHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours earlier',
      one: '1 hour earlier',
    );
    return '$_temp0';
  }

  @override
  String parentDistanceDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days earlier',
      one: '1 day earlier',
    );
    return '$_temp0';
  }

  @override
  String parentDistanceBetween(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes between them in the graph',
      one: '1 change between them in the graph',
      zero: 'right below',
    );
    return '$_temp0';
  }

  @override
  String parentDistance(String time, String between) {
    return '$time · $between';
  }

  @override
  String get inspectorNewOnTop => 'New change on top';

  @override
  String get inspectorEdit => 'Edit';

  @override
  String get inspectorSquash => 'Squash into parent';

  @override
  String get inspectorSquashMenu => 'Squash';

  @override
  String get inspectorAbsorb => 'Absorb into ancestors';

  @override
  String get inspectorAbsorbNothing => 'Nothing to absorb: no part belongs to an earlier change.';

  @override
  String get inspectorDescriptionChanged => 'The description changed since you opened this.';

  @override
  String get inspectorLoadNewDescription => 'Load new';

  @override
  String get inspectorSquashConfirm => 'Squash';

  @override
  String get inspectorSelectAll => 'Pick all';

  @override
  String get inspectorDeselectAll => 'Unpick all';

  @override
  String get inspectorCommit => 'Commit';

  @override
  String get inspectorCommitAll => 'Commit all';

  @override
  String get inspectorSplit => 'Split';

  @override
  String inspectorComposerBookmarkHere(String name) {
    return '$name lands here';
  }

  @override
  String inspectorComposerBookmarkPair(String first, String second) {
    return '$first and $second';
  }

  @override
  String inspectorComposerBookmarkCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bookmarks',
    );
    return '$_temp0';
  }

  @override
  String inspectorComposerBookmarksMove(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'move',
      one: 'moves',
    );
    return '$names $_temp0 to the new working copy';
  }

  @override
  String inspectorComposerBookmarksStay(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'stay',
      one: 'stays',
    );
    return '$names $_temp0 on this change, with what you picked';
  }

  @override
  String get inspectorSplitAllHint =>
      'Everything is picked — Split needs something left behind. To describe this change, click its description.';

  @override
  String get inspectorComposerSummaryAt => 'Subject: what you did';

  @override
  String get inspectorComposerSummarySplit => 'Subject: what the picked parts do';

  @override
  String get inspectorComposerNewWorkingCopy => 'New working copy';

  @override
  String get inspectorComposerStays => 'stays here to keep working';

  @override
  String get inspectorComposerRest => 'Rest';

  @override
  String inspectorComposerKeeps(String subject) {
    return 'keeps “$subject”';
  }

  @override
  String get inspectorComposerSelected => 'Picked';

  @override
  String get inspectorComposerEverything => 'Everything';

  @override
  String get inspectorComposerEmpty => 'empty';

  @override
  String get inspectorComposerNoDescription => 'no description yet';

  @override
  String inspectorComposerMessage(String summary) {
    return '“$summary”';
  }

  @override
  String get inspectorDiscard => 'Discard';

  @override
  String inspectorDraftsDiscardTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Discard $count unsaved descriptions?',
      one: 'Discard your unsaved description?',
    );
    return '$_temp0';
  }

  @override
  String inspectorDraftsDiscardBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'You typed them in the inspector and haven’t saved them. Cancel keeps them here.',
      one: 'You typed it in the inspector and haven’t saved it. Cancel keeps it here.',
    );
    return '$_temp0';
  }

  @override
  String inspectorDraftsDiscardConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Discard descriptions',
      one: 'Discard description',
    );
    return '$_temp0';
  }

  @override
  String get inspectorComposerKeepsAt => 'Keeps';

  @override
  String get inspectorComposerThisKeeps => 'This change keeps';

  @override
  String get inspectorComposerDiscarded => 'Discarded';

  @override
  String get inspectorComposerDiscardStays => 'description and descendants stay';

  @override
  String get inspectorComposerDiscardBack => 'set back to the parent’s content';

  @override
  String get inspectorAbandon => 'Abandon';

  @override
  String get inspectorBusy => 'Another action is running';

  @override
  String get inspectorChanges => 'Files';

  @override
  String get inspectorLoadingChanges => 'Loading files';

  @override
  String inspectorFileCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
    );
    return '$_temp0';
  }

  @override
  String get inspectorFileNew => 'new';

  @override
  String get inspectorFileDeleted => 'deleted';

  @override
  String inspectorFileFrom(String old) {
    return 'from $old';
  }

  @override
  String get inspectorEmptyWorkingCopy => 'No file changes yet — whatever you edit in your editor lands here.';

  @override
  String get inspectorEmptyMerge => 'A merge — no file changes of its own.';

  @override
  String get inspectorEmptyRoot => 'The root of all history.';

  @override
  String get inspectorEmpty => 'This change has no file changes.';

  @override
  String get inspectorBookmarkLocal => 'local';

  @override
  String get inspectorBookmarkRemote => 'remote';

  @override
  String get inspectorBookmarkConflicted => 'conflicted';

  @override
  String toastRevisionNotFound(String id) {
    return 'Revision `$id` doesn\'t exist';
  }

  @override
  String inspectorViewedCount(int viewed, int total) {
    return '$viewed/$total viewed';
  }

  @override
  String inspectorViewedCountTooltip(int viewed, int total) {
    return '$viewed of $total files viewed';
  }

  @override
  String get inspectorAllViewed => 'all viewed';

  @override
  String get inspectorMarkAllViewed => 'Mark all';

  @override
  String get inspectorResetViewed => 'Reset';

  @override
  String get inspectorViewed => 'Viewed';

  @override
  String get inspectorConflict => 'Conflict';

  @override
  String inspectorFileConflictTooltip(String path) {
    return '$path · conflict';
  }

  @override
  String inspectorFolderConflictTooltip(String path) {
    return '$path · holds a conflict';
  }

  @override
  String get inspectorMarkViewed => 'Mark as viewed';

  @override
  String get inspectorMarkNotViewed => 'Mark as not viewed';

  @override
  String get inspectorViewedFolded => 'Viewed — diff collapsed. Click to expand it.';

  @override
  String get inspectorFileList => 'File list';

  @override
  String get inspectorFileListFlat => 'Flat list';

  @override
  String get inspectorFileListTree => 'Tree';

  @override
  String get fileMasksButtonTooltip => 'Hide files by name';

  @override
  String fileMasksButtonActiveTooltip(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hiding files matching $count masks',
      one: 'Hiding files matching 1 mask',
    );
    return '$_temp0';
  }

  @override
  String get fileMasksPopoverLabel => 'Hide files';

  @override
  String get fileMasksTitle => 'Hide files matching';

  @override
  String get fileMasksPlaceholder => 'Add a mask, e.g. *.g.dart  ↵';

  @override
  String get fileMasksFieldLabel => 'New file mask';

  @override
  String fileMasksStopHiding(String mask) {
    return 'Stop hiding $mask';
  }

  @override
  String fileMasksHideMask(String mask) {
    return 'Hide $mask';
  }

  @override
  String fileMasksRemove(String mask) {
    return 'Remove $mask';
  }

  @override
  String get fileMasksRemoveTooltip => 'Remove from the list';

  @override
  String get fileMasksFooter =>
      '* and ? match inside a name, ** across folders. A mask with “/” matches the path. Separate several with commas.';

  @override
  String fileMasksHint(int count, String showing, String picked) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files match your masks',
      one: '1 file matches your masks',
    );
    String _temp1 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files hidden',
      one: '1 file hidden',
    );
    String _temp2 = intl.Intl.selectLogic(
      showing,
      {
        'true': '$_temp0',
        'other': '$_temp1',
      },
    );
    String _temp3 = intl.Intl.selectLogic(
      picked,
      {
        'all': ' · all picked',
        'some': ' · some picked',
        'none': ' · none picked',
        'other': '',
      },
    );
    return '$_temp2$_temp3';
  }

  @override
  String fileMasksPickHidden(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pick the $count hidden files',
      one: 'Pick the hidden file',
    );
    return '$_temp0';
  }

  @override
  String get fileMasksShow => 'Show';

  @override
  String get fileMasksHideShown => 'Hide';

  @override
  String get fileMasksMasks => 'Masks…';

  @override
  String fileMasksMaskedTooltip(String path) {
    return '$path · hidden by a file mask';
  }

  @override
  String get fileMasksMaskedLabel => 'hidden by a file mask';

  @override
  String inspectorCopyPath(String path) {
    return 'Click to copy $path';
  }

  @override
  String get inspectorCopyPathHint => 'Copies the absolute path';

  @override
  String get inspectorCopyName => 'Copy name';

  @override
  String get filesChooseEditor => 'Choose editor…';

  @override
  String get filesChooseEditorHint => 'Settings › General › Editor';

  @override
  String filesOpenIn(String editor) {
    return 'Open in $editor';
  }

  @override
  String filesOpenInAtLine(String editor, int line) {
    return 'Open in $editor at line $line';
  }

  @override
  String filesLinePastEnd(int line) {
    return 'Line $line is not in the file on disk — opens at its start';
  }

  @override
  String get filesEditorCustom => 'Editor';

  @override
  String get filesReveal => 'Reveal in Finder';

  @override
  String get filesCopyPath => 'Copy path';

  @override
  String get filesCopyRelativePath => 'Copy relative path';

  @override
  String get filesIgnore => 'Ignore…';

  @override
  String get filesCopyPathLine => 'Copy path:line';

  @override
  String get filesOnDiskNote => 'Opens the file on disk — @’s version; a later change may have moved its lines.';

  @override
  String filesNotOnDisk(String path) {
    return '$path is not in the working copy.';
  }

  @override
  String filesStartFailed(String program, String reason) {
    return 'Could not start $program: $reason';
  }

  @override
  String get filesStartNotFound => 'not found on the login shell’s PATH';

  @override
  String get inspectorDiffLayout => 'Diff layout';

  @override
  String get inspectorDiffUnified => 'Unified';

  @override
  String get inspectorDiffSideBySide => 'Side by side';

  @override
  String get inspectorDiffBinary => 'Binary file';

  @override
  String get inspectorDiffModeChange => 'Executable bit changed';

  @override
  String inspectorPartPick(int count, int start, int end) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pick lines $start–$end',
      one: 'Pick line $start',
    );
    return '$_temp0';
  }

  @override
  String inspectorPartUnpick(int count, int start, int end) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Unpick lines $start–$end',
      one: 'Unpick line $start',
    );
    return '$_temp0';
  }

  @override
  String get inspectorShowMore => 'Show more';

  @override
  String get inspectorShowLess => 'Show less';

  @override
  String get inspectorSplitLabel => 'Files and diff';

  @override
  String get inspectorSplitTooltip => 'Drag to resize · double-click to reset';

  @override
  String get inspectorModeCheck => 'Pick the executable bit';

  @override
  String get inspectorDiffNoLines => 'No line changes';

  @override
  String get inspectorDiffOnlyWhitespace => 'Only whitespace changed in this file.';

  @override
  String inspectorDiffOptions(String whitespace, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count context lines',
      one: '1 context line',
    );
    return 'Diff options — $whitespace, $_temp0';
  }

  @override
  String inspectorDiffOptionsUnreadable(String whitespace) {
    return 'Diff options — $whitespace, context lines unreadable';
  }

  @override
  String get diffWhitespaceHead => 'Whitespace';

  @override
  String get diffWhitespaceShowAll => 'Show all whitespace';

  @override
  String get diffWhitespaceIgnoreAmount => 'Ignore changes in amount';

  @override
  String get diffWhitespaceIgnoreAll => 'Ignore all whitespace';

  @override
  String get diffContextHead => 'Context lines';

  @override
  String get diffSideBySideHead => 'Side by side';

  @override
  String get diffScrollTogether => 'Scroll sides together';

  @override
  String get diffContextDefault => 'jj’s default';

  @override
  String get diffContextFromRepo => 'Set in this repository’s config, which wins';

  @override
  String get diffOptionsNote =>
      'Every diff follows these. Choosing Context lines writes jj’s diff.color-words.context to your user config, as Settings › General › Diffs does. A picked part shows its hidden whitespace lines, so a commit holds nothing you didn’t see.';

  @override
  String inspectorGapClosed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count more lines with only whitespace changes',
      one: '1 more line with only whitespace changes',
    );
    return '$_temp0';
  }

  @override
  String inspectorGapOpen(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines with only whitespace changes',
      one: '1 line with only whitespace changes',
    );
    return '$_temp0';
  }

  @override
  String inspectorUnchangedLines(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unchanged lines',
      one: '1 unchanged line',
    );
    return '$_temp0';
  }

  @override
  String inspectorUnchangedShow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show $count lines',
      one: 'Show 1 line',
    );
    return '$_temp0';
  }

  @override
  String inspectorUnchangedShowBelow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show $count lines below',
      one: 'Show 1 line below',
    );
    return '$_temp0';
  }

  @override
  String inspectorUnchangedShowAbove(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show $count lines above',
      one: 'Show 1 line above',
    );
    return '$_temp0';
  }

  @override
  String get inspectorUnchangedShowAll => 'Show all';

  @override
  String get inspectorGapShow => 'Show';

  @override
  String inspectorGapShowLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show $count lines with only whitespace changes',
      one: 'Show 1 line with only whitespace changes',
    );
    return '$_temp0';
  }

  @override
  String inspectorGapHideLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hide $count lines with only whitespace changes',
      one: 'Hide 1 line with only whitespace changes',
    );
    return '$_temp0';
  }

  @override
  String get inspectorGapHide => 'Hide';

  @override
  String get inspectorGapHideTooltip => 'Hide these lines again';

  @override
  String inspectorFoldText(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines',
      one: '1 line',
    );
    return '⋯ $_temp0 changed whitespace only';
  }

  @override
  String get inspectorFoldShowTooltip => 'Show these lines';

  @override
  String get inspectorFoldPick => 'Pick these whitespace-only lines';

  @override
  String get inspectorFoldUnpick => 'Unpick these whitespace-only lines';

  @override
  String toastAbandoned(String changes) {
    return 'Abandoned $changes';
  }

  @override
  String toastReverted(String change, String inverse) {
    return 'Reverted $change — $inverse undoes it';
  }

  @override
  String toastRevertedAlone(String change) {
    return 'Reverted $change';
  }

  @override
  String toastSquashedIntoParent(String source) {
    return 'Squashed $source into its parent';
  }

  @override
  String toastSquashed(String source, String destination) {
    return 'Squashed $source into $destination';
  }

  @override
  String toastAbsorbed(int count, String source) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Absorbed $source into $count changes',
      one: 'Absorbed $source into 1 change',
    );
    return '$_temp0';
  }

  @override
  String toastCommitted(String change, String subject) {
    return 'Committed $change · “$subject”';
  }

  @override
  String toastCommittedAlone(String change) {
    return 'Committed $change';
  }

  @override
  String toastSplit(String change, String rest) {
    return 'Split $change — the rest is now $rest';
  }

  @override
  String toastSplitAlone(String change) {
    return 'Split $change';
  }

  @override
  String toastBookmarkCreated(String names, String target) {
    return 'Created $names on $target';
  }

  @override
  String toastBookmarkDeleted(String names) {
    return 'Deleted $names';
  }

  @override
  String toastBookmarkMoved(String names, String target) {
    return 'Moved $names to $target';
  }

  @override
  String toastRebasedOnto(String source, String target) {
    return 'Moved $source onto $target';
  }

  @override
  String toastRebasedAfter(String source, String target) {
    return 'Inserted $source after $target';
  }

  @override
  String toastRebasedBefore(String source, String target) {
    return 'Inserted $source before $target';
  }

  @override
  String toastMerged(String first, String second) {
    return 'Merged $first and $second in a new change';
  }

  @override
  String toastDuplicated(String source, String target) {
    return 'Duplicated $source onto $target';
  }

  @override
  String get dropMoveHere => 'Move here';

  @override
  String get dropMoveOnly => 'Move only this change';

  @override
  String get dropInsertAfter => 'Insert after';

  @override
  String get dropInsertBefore => 'Insert before';

  @override
  String get dropSquash => 'Squash into this change';

  @override
  String get dropNewMerge => 'New merge change';

  @override
  String get dropDuplicate => 'Duplicate here';

  @override
  String dropMoveBookmark(String name) {
    return 'Move $name here';
  }

  @override
  String get dropMoveInto => 'Move into this change';

  @override
  String get dropNewAfter => 'Into a new change after';

  @override
  String get dropNewBefore => 'Into a new change before';

  @override
  String get dragHintDiff => 'Drop on the change it belongs to';

  @override
  String dragDiffFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
    );
    return '$_temp0';
  }

  @override
  String dragDiffHunksOf(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count parts of $name',
      one: 'a part of $name',
    );
    return '$_temp0';
  }

  @override
  String dragDiffHunksFrom(int count, int files) {
    return '$count parts from $files files';
  }

  @override
  String toastMovedInto(String what, String target) {
    return 'Moved $what into $target';
  }

  @override
  String toastMovedNewAfter(String what, String target) {
    return 'Moved $what into a new change after $target';
  }

  @override
  String toastMovedNewBefore(String what, String target) {
    return 'Moved $what into a new change before $target';
  }

  @override
  String toastDiscarded(String what, String target) {
    return 'Discarded $what from $target';
  }

  @override
  String get dragBackwardsWarning => 'The bookmark leaves commits behind.';

  @override
  String get dragBackwardsWarningRemote =>
      'The bookmark leaves commits behind. A push takes them off the remote’s bookmark too.';

  @override
  String get dropMenuLabel => 'Drop actions';

  @override
  String get dragHintChange => 'Drop on a change';

  @override
  String get dragHintBookmark => 'Drop on the change it should point to';

  @override
  String toastBookmarkRenamed(String oldName, String newName) {
    return 'Renamed $oldName to $newName';
  }

  @override
  String toastBookmarkTracked(String name) {
    return 'Started tracking $name';
  }

  @override
  String toastBookmarkUntracked(String name) {
    return 'Stopped tracking $name';
  }

  @override
  String toastBookmarkForgot(String name) {
    return 'Forgot $name';
  }

  @override
  String toastTagSet(String names, String target) {
    return 'Created tag $names on $target';
  }

  @override
  String toastTagMoved(String names, String target) {
    return 'Moved tag $names to $target';
  }

  @override
  String toastTagDeleted(String names) {
    return 'Deleted tag $names';
  }

  @override
  String toastTagTracked(String name) {
    return 'Started tracking tag $name';
  }

  @override
  String toastTagUntracked(String name) {
    return 'Stopped tracking tag $name';
  }

  @override
  String toastIgnored(String rule) {
    return 'Ignored $rule';
  }

  @override
  String toastIgnoredStopped(String rule, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
    );
    return 'Ignored $rule · stopped tracking $_temp0';
  }

  @override
  String toastTrackedAgain(String rule) {
    return 'Tracked again. The rule $rule stays.';
  }

  @override
  String toastUndid(String command) {
    return 'Undid $command';
  }

  @override
  String toastRedid(String command) {
    return 'Redid $command';
  }

  @override
  String get toastUndo => 'Undo';

  @override
  String get toastPicksClearedIgnoring =>
      'Picks cleared — ignoring whitespace splits this change into different parts.';

  @override
  String get toastPicksClearedShowing =>
      'Picks cleared — showing all whitespace splits this change into different parts.';

  @override
  String get toastRedo => 'Redo';

  @override
  String get toastRetry => 'Retry';

  @override
  String get toastNothingUndone => 'Nothing undone — another operation came after it';

  @override
  String get toastNoIgnoreFile => 'Nothing ignored — every .gitignore here is a link, and jj skips those.';

  @override
  String toastNothingRan(String reason) {
    return 'Nothing ran — $reason';
  }

  @override
  String get toastNothingRedone => 'Nothing redone — another operation came after it';

  @override
  String toastStepsStopped(int done, int steps) {
    return 'Stopped after step $done of $steps: another operation came in between.';
  }

  @override
  String toastStaleUpdateFailed(String reason) {
    return 'Updating the working copy failed — $reason';
  }

  @override
  String toastOpened(String name) {
    return 'Opened $name';
  }

  @override
  String toastListAnd(String head, String last) {
    return '$head and $last';
  }

  @override
  String toastListComma(String head, String next) {
    return '$head, $next';
  }

  @override
  String get menuFile => 'File';

  @override
  String get menuEdit => 'Edit';

  @override
  String get menuView => 'View';

  @override
  String get menuChange => 'Change';

  @override
  String get menuGo => 'Go';

  @override
  String get menuWindow => 'Window';

  @override
  String get menuHelp => 'Help';

  @override
  String get menuOpenRecent => 'Open Recent';

  @override
  String get menuCloseWindow => 'Close Window';

  @override
  String menuUndo(String action) {
    return 'Undo $action';
  }

  @override
  String get menuUndoPlain => 'Undo';

  @override
  String menuRedo(String action) {
    return 'Redo $action';
  }

  @override
  String get menuRedoPlain => 'Redo';

  @override
  String get menuCut => 'Cut';

  @override
  String get menuCopy => 'Copy';

  @override
  String get menuPaste => 'Paste';

  @override
  String get menuSelectAll => 'Select All';

  @override
  String get menuFind => 'Find';

  @override
  String get menuFree => 'Free';

  @override
  String get menuCompact => 'Compact';

  @override
  String get menuDetailedCards => 'Detailed Cards';

  @override
  String get menuGroupStacks => 'Group Stacks';

  @override
  String get menuEditConfigurations => 'Edit Configurations…';

  @override
  String get menuShowMinimap => 'Show Minimap';

  @override
  String get menuReload => 'Reload';

  @override
  String get menuZoomIn => 'Zoom In';

  @override
  String get menuZoomOut => 'Zoom Out';

  @override
  String get menuActualSize => 'Actual Size';

  @override
  String get menuEnterFullScreen => 'Enter Full Screen';

  @override
  String get menuExitFullScreen => 'Exit Full Screen';

  @override
  String get menuNewChange => 'New Change';

  @override
  String get menuDescribe => 'Describe…';

  @override
  String menuDescribeTarget(String target) {
    return 'Describe $target';
  }

  @override
  String get menuChangeEdit => 'Edit';

  @override
  String menuChangeEditTarget(String target) {
    return 'Edit $target';
  }

  @override
  String get menuSquash => 'Squash into Parent';

  @override
  String menuSquashTarget(String target) {
    return 'Squash $target into Parent';
  }

  @override
  String get menuAbsorb => 'Absorb into Ancestors';

  @override
  String menuAbsorbTarget(String target) {
    return 'Absorb $target into Ancestors';
  }

  @override
  String menuAbsorbName(String target) {
    return 'Absorb $target';
  }

  @override
  String menuRebaseOnto(String source, String target) {
    return 'Move $source onto $target';
  }

  @override
  String menuRebaseAfter(String source, String target) {
    return 'Insert $source after $target';
  }

  @override
  String menuRebaseBefore(String source, String target) {
    return 'Insert $source before $target';
  }

  @override
  String menuDuplicateOnto(String source, String target) {
    return 'Duplicate $source onto $target';
  }

  @override
  String menuNewMerge(String first, String second) {
    return 'New Merge Change of $first and $second';
  }

  @override
  String menuCommitTarget(String target) {
    return 'Commit $target';
  }

  @override
  String menuSplitTarget(String target) {
    return 'Split $target';
  }

  @override
  String menuDiscardTarget(String target) {
    return 'Discard in $target';
  }

  @override
  String get menuRevert => 'Revert';

  @override
  String menuRevertTarget(String target) {
    return 'Revert $target';
  }

  @override
  String get menuAbandon => 'Abandon';

  @override
  String menuAbandonTarget(String target) {
    return 'Abandon $target';
  }

  @override
  String menuBookmarkCreate(String names) {
    return 'Create Bookmark $names';
  }

  @override
  String menuBookmarkDelete(String names) {
    return 'Delete Bookmark $names';
  }

  @override
  String menuBookmarkMove(String names) {
    return 'Move Bookmark $names';
  }

  @override
  String menuBookmarkRename(String names) {
    return 'Rename Bookmark $names';
  }

  @override
  String menuBookmarkTrack(String name) {
    return 'Track $name';
  }

  @override
  String menuBookmarkUntrack(String name) {
    return 'Untrack $name';
  }

  @override
  String menuBookmarkForget(String name) {
    return 'Forget Bookmark $name';
  }

  @override
  String menuTagSet(String names) {
    return 'Create Tag $names';
  }

  @override
  String menuTagMove(String names) {
    return 'Move Tag $names';
  }

  @override
  String menuTagDelete(String names) {
    return 'Delete Tag $names';
  }

  @override
  String menuTagTrack(String name) {
    return 'Track Tag $name';
  }

  @override
  String menuTagUntrack(String name) {
    return 'Untrack Tag $name';
  }

  @override
  String menuStopTracking(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Files',
      one: '1 File',
    );
    return 'Stop Tracking $_temp0';
  }

  @override
  String get menuFetch => 'Fetch';

  @override
  String get menuPush => 'Push…';

  @override
  String get menuGoSelection => 'Selection';

  @override
  String get menuGoWorkingCopy => 'Working Copy (@)';

  @override
  String get menuGoParent => 'Parent';

  @override
  String get menuGoChild => 'Child';

  @override
  String menuAppHelp(String app) {
    return '$app Help';
  }

  @override
  String menuToolDocumentation(String tool) {
    return '$tool Documentation ↗';
  }

  @override
  String menuRestoreOperation(String operation) {
    return 'Restore to $operation';
  }

  @override
  String get undoTimelineTitle => 'Undo Timeline';

  @override
  String get undoTimelineUndo => 'Undo';

  @override
  String get undoTimelineRedo => 'Redo';

  @override
  String get undoTimelineRestore => 'Restore to here';

  @override
  String get undoTimelineShowChanges => 'Show changes';

  @override
  String get operationChangesBack => 'Back';

  @override
  String get operationChangesClosed => 'The project closed before its changes were read.';

  @override
  String get operationChangesMerge => 'This operation merges several operations; jj shows no changes for it.';

  @override
  String get operationChangesNone => 'jj shows no changes for this operation.';

  @override
  String get operationChangesNoFiles => 'No file changes';

  @override
  String get undoTimelineNoRunner => 'Available once the graph is shown';

  @override
  String get undoTimelineBusy => 'Another action is running';

  @override
  String get undoTimelineRootParent => 'Undoing it would restore the root operation';

  @override
  String get undoTimelineNothingToRedo => 'Nothing to redo';

  @override
  String undoTimelineLoadFailed(String detail) {
    return 'The operation log could not be read: $detail';
  }

  @override
  String undoTimelineRow(String description, String when) {
    return '$description, $when';
  }

  @override
  String undoTimelineRowWorkspace(String description, String when, String workspace) {
    return '$description, $when, workspace $workspace';
  }

  @override
  String get bookmarksTitle => 'Bookmarks';

  @override
  String bookmarksMore(int count) {
    return '+$count more';
  }

  @override
  String bookmarksEmpty(String command) {
    return 'No bookmarks yet. Create one with `$command`.';
  }

  @override
  String bookmarksLoadFailed(String detail) {
    return 'The bookmarks could not be read: $detail';
  }

  @override
  String bookmarksRow(String name, String state) {
    return '$name — $state';
  }

  @override
  String bookmarksTagTwin(String name, String id) {
    return 'A tag is named $name too. jj reads the name as the tag, so New change here starts on the tag’s commit, $id.';
  }

  @override
  String get bookmarksStateDeletedShort => 'deleted';

  @override
  String get bookmarksStateNotCreatedShort => 'not created yet';

  @override
  String get bookmarksStateDivergentShort => 'divergent';

  @override
  String get bookmarksStateLocal => 'local only';

  @override
  String get bookmarksStateRemote => 'remote only, not tracked';

  @override
  String get bookmarksStateDeleted => 'deleted, still tracking a remote';

  @override
  String get bookmarksStateNotCreated => 'not created on the remote yet';

  @override
  String get bookmarksStateConflicted => 'conflicted';

  @override
  String get bookmarksStateDivergent => 'divergent';

  @override
  String bookmarksStateSynced(String other) {
    return 'in sync with $other';
  }

  @override
  String bookmarksStateAhead(String other, String count) {
    return 'ahead of $other by $count';
  }

  @override
  String bookmarksStateBehind(String other, String count) {
    return 'behind $other by $count';
  }

  @override
  String bookmarksStateDiverged(String other) {
    return 'diverged from $other';
  }

  @override
  String bookmarksStateDiffers(String other) {
    return 'differs from $other';
  }

  @override
  String bookmarksStateNotPushed(String other) {
    return 'not on $other yet';
  }

  @override
  String get bookmarksTrack => 'Track';

  @override
  String get bookmarksUntrack => 'Untrack';

  @override
  String get bookmarksBusy => 'Another action is running';

  @override
  String get bookmarksFilter => 'Filter bookmarks';

  @override
  String bookmarksNoMatch(String query) {
    return 'No bookmark matches “$query”.';
  }

  @override
  String get tagsTitle => 'Tags';

  @override
  String tagsEmpty(String command) {
    return 'No tags yet. Create one with `$command`.';
  }

  @override
  String tagsLoadFailed(String detail) {
    return 'The tags could not be read: $detail';
  }

  @override
  String get tagsFilter => 'Filter tags';

  @override
  String tagsNoMatch(String query) {
    return 'No tag matches “$query”.';
  }

  @override
  String get refsNewHere => 'New change here';

  @override
  String get refsDelete => 'Delete…';

  @override
  String get refsRename => 'Rename…';

  @override
  String get refsCopyName => 'Copy name';

  @override
  String get refsActions => 'Actions';

  @override
  String refDeleteTitle(String name) {
    return 'Delete $name?';
  }

  @override
  String refDeleteBodyBookmark(String remotes) {
    return 'The bookmark is also on $remotes. Where should it go?';
  }

  @override
  String refDeleteBodyTag(String remotes) {
    return 'The tag is also on $remotes. Where should it go?';
  }

  @override
  String get refDeleteChoices => 'Where to delete';

  @override
  String refDeleteOnlyHere(String remotes) {
    return 'Only here — keep it on $remotes';
  }

  @override
  String refDeleteOnlyHereNote(String remotes) {
    return 'Undo works. $remotes keeps it; it stays here as an untracked remote bookmark.';
  }

  @override
  String refDeleteOnlyHereNoteTag(String remotes) {
    return '$remotes keeps it; it stays here as an untracked remote tag. Undo brings the tag back, still untracked.';
  }

  @override
  String refDeleteOnPush(String remotes) {
    return 'Here, and on $remotes when you push the deletion';
  }

  @override
  String get refDeleteOnPushNote =>
      'Undo works until you push. A plain push skips deletions; the Push window offers to push them.';

  @override
  String refDeleteNow(String remotes) {
    return 'Here and on $remotes now';
  }

  @override
  String refDeleteNowNoteBookmark(String remotes, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'lose',
      one: 'loses',
    );
    return 'Can’t be undone: $remotes $_temp0 the bookmark.';
  }

  @override
  String refDeleteNowNoteTag(String remotes, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'lose',
      one: 'loses',
    );
    return 'Can’t be undone: $remotes $_temp0 the tag.';
  }

  @override
  String get refDeleteDefault => 'default';

  @override
  String get refDeleteConfirm => 'Delete';

  @override
  String ignoreTitle(String name) {
    return 'Ignore $name';
  }

  @override
  String get ignoreWhat => 'Ignore';

  @override
  String get ignoreWhatChoices => 'What to ignore';

  @override
  String get ignoreOnlyFile => 'Only this file';

  @override
  String ignoreNamed(String name) {
    return 'Files named $name anywhere';
  }

  @override
  String ignoreNamedBelow(String name, String folder) {
    return 'Files named $name in $folder and below';
  }

  @override
  String ignoreKind(String pattern) {
    return 'All $pattern files anywhere';
  }

  @override
  String ignoreKindBelow(String pattern, String folder) {
    return 'All $pattern files in $folder and below';
  }

  @override
  String ignoreKindHere(String pattern, String folder) {
    return 'All $pattern files directly in $folder';
  }

  @override
  String ignoreKindInRoot(String pattern) {
    return 'All $pattern files directly in the project’s folder';
  }

  @override
  String ignoreFolder(String folder) {
    return 'The folder $folder';
  }

  @override
  String get ignorePattern => 'Pattern';

  @override
  String get ignorePlace => 'Add to';

  @override
  String get ignorePlaceProject => '.gitignore in the project';

  @override
  String ignorePlaceFolder(String folder) {
    return '.gitignore in $folder';
  }

  @override
  String ignorePlaceExclude(String path) {
    return '$path (not committed)';
  }

  @override
  String ignorePlaceGlobal(String path) {
    return 'Global ignore file ($path)';
  }

  @override
  String get ignoreNoteProject => 'Committed with the project.';

  @override
  String get ignoreNoteExclude => 'Holds in this repository only.';

  @override
  String get ignoreNoteGlobal => 'Holds in all repositories on this Mac.';

  @override
  String get ignoreRule => 'Rule';

  @override
  String get ignoreStop => 'Stop tracking';

  @override
  String ignoreStopFile(String path) {
    return 'Stop tracking $path';
  }

  @override
  String ignoreStopAll(String group) {
    return 'Stop tracking all: $group';
  }

  @override
  String get ignoreNew => 'New in @';

  @override
  String get ignoreCommitted => 'Committed';

  @override
  String ignoreCount(int count, int total) {
    return '$count of $total';
  }

  @override
  String get ignoreKept => 'jj keeps tracking the files you don’t pick, despite the rule.';

  @override
  String get ignoreNoMatch => 'No file in @ matches. The rule holds for new files.';

  @override
  String ignoreWarnOne(String path) {
    return '$path is already committed. @ will record it as deleted, so others lose it when they pull. Your copy stays, until you move to an older change and back.';
  }

  @override
  String ignoreWarnMany(int count) {
    return '$count files are already committed. @ will record them as deleted, so others lose them when they pull. Your copy stays, until you move to an older change and back.';
  }

  @override
  String get ignoreConfirm => 'Ignore';

  @override
  String get ignoreConfirmStop => 'Ignore and stop tracking';

  @override
  String get toastPushBusy => 'another fetch or push is running';

  @override
  String toastPushFailed(String detail) {
    return 'The push failed: $detail';
  }

  @override
  String get cardMenuNewOnTop => 'New change on top';

  @override
  String get cardMenuInsertAfter => 'Insert after';

  @override
  String get cardMenuInsertBefore => 'Insert before';

  @override
  String get cardMenuEdit => 'Edit';

  @override
  String get cardMenuEditAlready => 'Already the working copy';

  @override
  String get cardMenuDescribe => 'Describe…';

  @override
  String get cardMenuSquash => 'Squash into parent';

  @override
  String get cardMenuAbsorb => 'Absorb into ancestors';

  @override
  String get cardMenuSquashMerge => 'A merge has more than one parent';

  @override
  String get cardMenuSquashParentImmutable => 'The parent is immutable';

  @override
  String get cardMenuCopy => 'Copy';

  @override
  String get cardMenuCopyChangeId => 'Change ID';

  @override
  String get cardMenuCopyDescription => 'Description';

  @override
  String get cardMenuRevert => 'Revert';

  @override
  String get cardMenuRevertAt => 'The revert lands below @ — @ itself can’t be reverted';

  @override
  String get cardMenuRevertNotAncestor => 'The revert lands below @ — only changes in @’s history';

  @override
  String get cardMenuRevertEmpty => 'Nothing to revert — the change is empty';

  @override
  String get cardMenuAbandon => 'Abandon';

  @override
  String get cardMenuImmutable => 'Immutable';

  @override
  String cardMenuImmutableReason(String reason) {
    return 'Immutable · $reason';
  }

  @override
  String get cardMenuImmutableCommits => 'Immutable commits…';

  @override
  String get cardMenuNoDescription => '(no description set)';

  @override
  String get cardMenuCreateBookmark => 'Create bookmark here…';

  @override
  String get cardMenuCreateTag => 'Create tag here…';

  @override
  String get tagMenuLabel => 'Tags';

  @override
  String tagMenuOnRemotes(String remotes) {
    return 'on $remotes';
  }

  @override
  String get tagMenuLocalOnly => 'local only';

  @override
  String get tagMenuReading => 'Reading tags…';

  @override
  String get tagMenuReadFailed => 'Couldn’t read the tags';

  @override
  String get tagMenuMoveHere => 'Move existing here…';

  @override
  String get nameSheetCreateTagTitle => 'Create tag here';

  @override
  String get nameSheetMoveTagHereTitle => 'Move a tag here';

  @override
  String get nameSheetTagNameLabel => 'Tag name';

  @override
  String get bookmarkMenuLabel => 'Bookmarks';

  @override
  String get bookmarkMenuRename => 'Rename…';

  @override
  String get bookmarkMenuMoveTo => 'Move to…';

  @override
  String get bookmarkMenuDelete => 'Delete';

  @override
  String get bookmarkMenuReading => 'Reading bookmarks…';

  @override
  String get bookmarkMenuReadFailed => 'Couldn’t read the bookmarks';

  @override
  String get bookmarkMenuCreate => 'Create bookmark here…';

  @override
  String get bookmarkMenuMoveHere => 'Move existing here…';

  @override
  String nameSheetRenameTitle(String name) {
    return 'Rename $name';
  }

  @override
  String nameSheetMoveToTitle(String name) {
    return 'Move $name to';
  }

  @override
  String get nameSheetCreateTitle => 'Create bookmark here';

  @override
  String get nameSheetMoveHereTitle => 'Move a bookmark here';

  @override
  String get nameSheetNameLabel => 'Bookmark name';

  @override
  String get nameSheetRevisionLabel => 'Revision';

  @override
  String nameSheetOn(String id) {
    return 'on $id';
  }

  @override
  String nameSheetHint(String verb) {
    return '↩ $verb · Esc cancels';
  }

  @override
  String get nameSheetRename => 'Rename';

  @override
  String get nameSheetMove => 'Move';

  @override
  String get nameSheetCreate => 'Create';

  @override
  String get nameSheetReplaced => 'Spaces and ~ ^ : ? * [ \\ become _';

  @override
  String nameSheetUnsigned(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Tagging makes $count commits immutable that revsets.git-sign-on-push names for signing: a later push skips them, so they go out without the signature. Push first, then tag.',
      one: 'Tagging makes 1 commit immutable that revsets.git-sign-on-push names for signing: a later push skips it, so it goes out without the signature. Push first, then tag.',
    );
    return '$_temp0';
  }

  @override
  String moveSheetUnsigned(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Moving the tag here makes $count commits immutable that revsets.git-sign-on-push names for signing: a later push skips them, so they go out without the signature. Push first, then move the tag.',
      one: 'Moving the tag here makes 1 commit immutable that revsets.git-sign-on-push names for signing: a later push skips it, so it goes out without the signature. Push first, then move the tag.',
    );
    return '$_temp0';
  }

  @override
  String refNameAlone(String text) {
    return 'Must not be “$text” alone';
  }

  @override
  String refNameStart(String text) {
    return 'Must not start with “$text”';
  }

  @override
  String refNameEnd(String text) {
    return 'Must not end with “$text”';
  }

  @override
  String refNameContain(String text) {
    return 'Must not contain “$text”';
  }

  @override
  String moveSheetNothing(String kind) {
    String _temp0 = intl.Intl.selectLogic(
      kind,
      {
        'tag': 'No tag to move',
        'other': 'No bookmark to move',
      },
    );
    return '$_temp0';
  }

  @override
  String moveSheetDirection(String direction) {
    String _temp0 = intl.Intl.selectLogic(
      direction,
      {
        'sideways': 'sideways',
        'other': 'backwards',
      },
    );
    return '$_temp0';
  }

  @override
  String get moveSheetDirectionTooltip => 'jj moves it there and shows a warning.';

  @override
  String moveSheetRowSpoken(String name, String note) {
    return '$name, $note';
  }

  @override
  String moveSheetNowOn(String id, String subject) {
    return 'now on $id $subject';
  }

  @override
  String moveSheetTagNote(String flag) {
    return 'A tag that already exists moves only with $flag.';
  }

  @override
  String moveSheetPublished(String name, String remote) {
    return '$name is on $remote — moving it changes a published tag. Anyone who fetched it keeps the old one; your next push of the tag moves it on $remote too.';
  }

  @override
  String get revsetConfigsTitle => 'jj log Configurations';

  @override
  String get revsetConfigsUnnamed => 'Unnamed';

  @override
  String get revsetConfigsNewName => 'New configuration';

  @override
  String revsetConfigsCopyName(String name) {
    return '$name copy';
  }

  @override
  String get revsetConfigsAdd => 'Add configuration';

  @override
  String get revsetConfigsRemove => 'Remove';

  @override
  String get revsetConfigsDuplicate => 'Duplicate';

  @override
  String get revsetConfigsMoveUp => 'Move up';

  @override
  String get revsetConfigsMoveDown => 'Move down';

  @override
  String get revsetConfigsBuiltIn => 'BUILT-IN';

  @override
  String get revsetConfigsCustom => 'CUSTOM';

  @override
  String revsetConfigsBuiltInDetail(String detail) {
    return 'Built-in · $detail';
  }

  @override
  String get revsetConfigsEmpty => 'No custom configurations yet.';

  @override
  String get revsetConfigsName => 'Name';

  @override
  String get revsetConfigsDefaultSearch => 'Default configuration';

  @override
  String get revsetConfigsDefaultHint => 'Listed first in the search menu — ✕ in the search field returns to it';

  @override
  String get revsetConfigsDefaultLockedHint => 'Used whenever no other configuration is the default';

  @override
  String get revsetConfigsFilters => 'Filters';

  @override
  String get revsetConfigsCombine => 'Combine';

  @override
  String get revsetConfigsMatchAll => 'Match all &';

  @override
  String get revsetConfigsMatchAny => 'Match any |';

  @override
  String get revsetConfigsIs => 'is';

  @override
  String get revsetConfigsNot => '~ not';

  @override
  String get revsetConfigsNotOnTooltip => 'Negated (~) — click to include';

  @override
  String get revsetConfigsNotOffTooltip => 'Click to exclude matches (~)';

  @override
  String get revsetConfigsFunction => 'Function';

  @override
  String get revsetConfigsMatch => 'Match';

  @override
  String revsetConfigsMode(String mode) {
    String _temp0 = intl.Intl.selectLogic(
      mode,
      {
        'substring': 'contains',
        'exact': 'is exactly',
        'glob': 'matches glob',
        'regex': 'matches regex',
        'prefix': 'path or folder',
        'file': 'exact file',
        'fileGlob': 'glob',
        'other': 'glob',
      },
    );
    return '$_temp0';
  }

  @override
  String revsetConfigsHint(String fn) {
    String _temp0 = intl.Intl.selectLogic(
      fn,
      {
        'author': 'Author name or email',
        'committer': 'Committer name or email',
        'mine': 'Changes authored by your user.email',
        'subject': 'First line of the description',
        'description': 'Full description text',
        'revset': 'Any revset, as jj log -r takes it',
        'other': 'Changes touching these paths',
      },
    );
    return '$_temp0';
  }

  @override
  String revsetConfigsDidYouMean(String names) {
    return 'Did you mean $names?';
  }

  @override
  String get revsetConfigsCaseInsensitive => 'Case-insensitive (-i)';

  @override
  String get revsetConfigsRemoveFilter => 'Remove filter';

  @override
  String revsetConfigsNoFilters(String expression) {
    return 'No filters — shows every change ($expression).';
  }

  @override
  String get revsetConfigsAuthoredBy => 'authored by';

  @override
  String get revsetConfigsCommand => 'Command';

  @override
  String revsetConfigsMatchesOf(String total) {
    return ' of $total changes match';
  }

  @override
  String get revsetConfigsCopy => 'Copy';

  @override
  String get revsetConfigsCopied => 'Copied';

  @override
  String get revsetConfigsReference => 'Revset reference ↗';

  @override
  String get revsetConfigsCancel => 'Cancel';

  @override
  String get revsetConfigsApply => 'Apply';

  @override
  String get revsetConfigsOk => 'OK';

  @override
  String get revsetConfigsDiscardTitle => 'Discard your edits?';

  @override
  String get revsetConfigsDiscardBody =>
      'Your edits to the configurations haven’t been applied. Cancel keeps them here.';

  @override
  String get revsetConfigsDiscard => 'Discard edits';

  @override
  String get settingsWindowTitle => 'Settings';

  @override
  String settingsWindowTitleProject(String project) {
    return '$project Settings';
  }

  @override
  String get settingsTabGeneral => 'General';

  @override
  String get settingsTabProject => 'Project';

  @override
  String get settingsTabsLabel => 'Settings';

  @override
  String get settingsOpenProjectFirst => 'Open a project first';

  @override
  String settingsScopeGeneral(String app) {
    return 'For $app on this Mac · jj settings go to';
  }

  @override
  String settingsScopeProject(String name) {
    return 'For $name only ·';
  }

  @override
  String settingsFooter(String viewOptions) {
    return 'How the graph looks lives with the graph: $viewOptions in the toolbar.';
  }

  @override
  String get settingsFooterViewOptions => 'View options';

  @override
  String settingsBackTo(String name) {
    return 'Back to $name';
  }

  @override
  String settingsFromScope(String scope) {
    String _temp0 = intl.Intl.selectLogic(
      scope,
      {
        'repo': 'repository',
        'other': '$scope',
      },
    );
    return 'From $_temp0 config';
  }

  @override
  String settingsAuthorFact(String name, String email, String command) {
    return '@ keeps the author $name <$email>. $command changes it.';
  }

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get settingsThemePaper => 'Paper';

  @override
  String get settingsThemeNight => 'Night';

  @override
  String get settingsThemeAuto => 'Auto';

  @override
  String get settingsDensity => 'Density';

  @override
  String get settingsDensityHint => 'Space between rows and cards. Text keeps its size.';

  @override
  String get settingsDensityCompact => 'Compact';

  @override
  String get settingsDensityBalanced => 'Balanced';

  @override
  String get settingsDensityComfy => 'Comfy';

  @override
  String get settingsZoom => 'Zoom';

  @override
  String get settingsZoomHint => 'Text and everything with it, in every window. ⌘+ ⌘− ⌘0';

  @override
  String settingsZoomStep(int percent) {
    return '$percent%';
  }

  @override
  String get settingsZoomActualSize => '100% (Actual Size)';

  @override
  String get settingsAccent => 'Accent colour';

  @override
  String get settingsAccentHint =>
      'Selection, focus and controls take the colour from System Settings › Appearance. Gold stays with @ and the primary action.';

  @override
  String get settingsAccentMacOS => 'Follow macOS';

  @override
  String get settingsAccentZanshin => 'Zanshin';

  @override
  String get settingsTooltipShow => 'Show tooltips after';

  @override
  String get settingsTooltipShowHint => 'How long the pointer rests on a control before its tooltip shows.';

  @override
  String get settingsTooltipHide => 'Hide tooltips after';

  @override
  String get settingsTooltipHideHint =>
      'Even while the pointer stays. Leave the control and come back to see it again.';

  @override
  String get settingsTooltipHideNever => 'Never';

  @override
  String settingsSeconds(double seconds) {
    final intl.NumberFormat secondsNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String secondsString = secondsNumberFormat.format(seconds);

    return '$secondsString s';
  }

  @override
  String settingsSecondsDefault(double seconds) {
    final intl.NumberFormat secondsNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String secondsString = secondsNumberFormat.format(seconds);

    return '$secondsString s · default';
  }

  @override
  String get settingsWhileScrolling => 'While you scroll';

  @override
  String get settingsHideControls => 'Hide controls';

  @override
  String get settingsHideControlsHint =>
      'Toolbars and panels step aside while you scroll the graph. The minimap stays.';

  @override
  String get settingsHideControlsSwitch => 'Hide controls while scrolling';

  @override
  String get settingsDiffs => 'Diffs';

  @override
  String get settingsDiffLayout => 'Layout';

  @override
  String get settingsDiffLayoutLabel => 'Diff layout';

  @override
  String get settingsDiffUnified => 'Unified';

  @override
  String get settingsDiffSideBySide => 'Side by side';

  @override
  String get settingsCodeFont => 'Code font';

  @override
  String get settingsCodeFontHint => 'The monospaced fonts on this Mac.';

  @override
  String settingsCodeFontBuiltIn(String family) {
    return '$family · built in';
  }

  @override
  String settingsCodeFontMissing(String family) {
    return '$family · not installed';
  }

  @override
  String settingsCodeFontMissingHint(String family, String fallback) {
    return '$family is not installed. The code uses $fallback.';
  }

  @override
  String get settingsCodeSize => 'Code size';

  @override
  String get settingsCodeSizeHint => 'Diffs and the config file. Zoom scales it like everything else.';

  @override
  String settingsCodeSizePoints(int size) {
    return '$size pt';
  }

  @override
  String settingsCodeSizeDefault(int size) {
    return '$size pt · default';
  }

  @override
  String get settingsDiffWhitespace => 'Whitespace';

  @override
  String get settingsDiffScrollTogether => 'Scroll sides together';

  @override
  String get settingsDiffScrollTogetherHint => 'Side by side: one horizontal scroll moves both sides.';

  @override
  String get settingsDiffScrollTogetherSwitch => 'Scroll both sides of a side-by-side diff together';

  @override
  String get settingsDiffWordMarks => 'Changed words';

  @override
  String get settingsDiffWordMarksHint => 'Marks the words that changed inside a line, where jj diff underlines them.';

  @override
  String get settingsDiffWordMarksSwitch => 'Mark changed words';

  @override
  String get settingsDiffInline => 'Inline changes';

  @override
  String get settingsDiffInlineHint =>
      'How often a line may switch between removed and added words before it shows as an old and a new line. Experimental in jj.';

  @override
  String get settingsDiffInlineNever => 'Never';

  @override
  String settingsDiffInlineUpTo(int count) {
    return 'Up to $count';
  }

  @override
  String get settingsDiffInlineAlways => 'Always';

  @override
  String get settingsDiffContext => 'Context lines';

  @override
  String get settingsDiffContextHint => 'Unchanged lines shown around each part.';

  @override
  String get settingsDiffFileList => 'File list';

  @override
  String get settingsDiffFileListFlat => 'Flat';

  @override
  String get settingsDiffFileListTree => 'Tree';

  @override
  String get settingsEditor => 'Editor';

  @override
  String get settingsEditorOpenIn => 'Open files in';

  @override
  String get settingsEditorNone => 'None';

  @override
  String settingsEditorLauncher(String app, String program) {
    return '$app — $program';
  }

  @override
  String get settingsEditorCustom => 'Custom command';

  @override
  String get settingsEditorCommand => 'Command';

  @override
  String settingsEditorCommandHint(String file, String line) {
    return '$file and $line are replaced; IntelliJ: idea --line $line $file';
  }

  @override
  String settingsEditorCommandNoFile(String file) {
    return 'The command must hold $file.';
  }

  @override
  String get settingsProjectSetsOwn => 'The open project sets its own value.';

  @override
  String settingsJjCantRead(String value) {
    return 'jj can’t read $value.';
  }

  @override
  String get settingsIdentity => 'Identity';

  @override
  String get settingsName => 'Name';

  @override
  String get settingsEmail => 'Email';

  @override
  String get settingsProjectEmail => 'Project email';

  @override
  String get settingsRemotes => 'Remotes';

  @override
  String get settingsFetchFrom => 'Fetch from';

  @override
  String get settingsPushTo => 'Push to';

  @override
  String get settingsNoRemotes => 'No remotes';

  @override
  String get settingsRemotePoll => 'Check for remote changes automatically';

  @override
  String get settingsRemotePollOff => 'Off';

  @override
  String get settingsRemotePoll5 => '5 min';

  @override
  String get settingsRemotePoll15 => '15 min';

  @override
  String settingsNotARemote(String name) {
    return '$name — not a remote';
  }

  @override
  String get settingsRemotesEmpty => 'No remotes yet. Fetch and push need one.';

  @override
  String get settingsRemoteNoFetchUrl => 'No fetch URL';

  @override
  String get settingsRemotePushLabel => 'push';

  @override
  String settingsRemoteRow(String name, String url) {
    return '$name, $url';
  }

  @override
  String settingsRemoteRowPush(String name, String url, String pushUrl) {
    return '$name, $url, push $pushUrl';
  }

  @override
  String settingsRemoteMore(String name) {
    return 'More for $name';
  }

  @override
  String get settingsRemoteRenameItem => 'Rename…';

  @override
  String get settingsRemoteSetUrlItem => 'Set URL…';

  @override
  String get settingsRemoteRemoveItem => 'Remove…';

  @override
  String get settingsRemoteAdd => 'Add remote…';

  @override
  String get settingsRemoteAddTitle => 'Add remote';

  @override
  String get settingsRemoteRenameTitle => 'Rename';

  @override
  String get settingsRemoteSetUrlTitle => 'Set URL';

  @override
  String get settingsRemoteName => 'Name';

  @override
  String get settingsRemoteNewName => 'New name';

  @override
  String get settingsRemoteUrl => 'URL';

  @override
  String get settingsRemotePushUrl => 'Push URL';

  @override
  String get settingsRemoteSameAsUrl => 'Same as URL';

  @override
  String get settingsRemoteAddPushHint =>
      'Optional. jj can’t remove a remote with a push URL later — git remote remove can.';

  @override
  String settingsRemoteRenameHint(String before, String after) {
    return 'Its remote bookmarks follow: $before becomes $after.';
  }

  @override
  String get settingsRemoteCredentialHint => 'Holds a credential, so it stays hidden. Type a new URL to replace it.';

  @override
  String get settingsRemotePushKeepHint => 'Empty leaves it as it is: jj can set a push URL, not remove one.';

  @override
  String get settingsRemoteCancel => 'Cancel';

  @override
  String get settingsRemoteAddVerb => 'Add';

  @override
  String get settingsRemoteRenameVerb => 'Rename';

  @override
  String get settingsRemoteSetUrlVerb => 'Set URL';

  @override
  String get settingsRemoteReservedHelp => 'jj uses the name git for the repository on disk. Choose another name.';

  @override
  String settingsRemoteNonstandardHelp(String command) {
    return 'Its git config has entries jj doesn’t manage, such as a push URL, so jj leaves it alone. $command removes it.';
  }

  @override
  String settingsRemoteRemoveTitle(String name) {
    return 'Remove $name?';
  }

  @override
  String settingsRemoteRemoveBody(String bookmark, String undo) {
    return 'Its remote bookmarks ($bookmark and the rest) leave this repository and git forgets its URLs. Your own bookmarks and changes stay. $undo can’t bring the URLs back.';
  }

  @override
  String get settingsRemoteRemoveConfirm => 'Remove remote';

  @override
  String get settingsConfigEdit => 'Edit…';

  @override
  String get settingsConfigTitle => 'Config file';

  @override
  String get settingsConfigIntroUser =>
      'jj’s settings for every repository on this Mac, as TOML. The rows in General write here too.';

  @override
  String settingsConfigIntroProject(String name) {
    return 'jj’s settings for $name only. They win over your user config.';
  }

  @override
  String get settingsConfigEdited => 'Edited';

  @override
  String get settingsConfigSaved => 'Saved';

  @override
  String get settingsConfigStale => 'The file changed on disk while you edited it.';

  @override
  String get settingsConfigReload => 'Reload';

  @override
  String settingsConfigEditorLabel(String path) {
    return 'Contents of $path';
  }

  @override
  String get settingsConfigNotSaved => 'Not saved';

  @override
  String settingsConfigNotSavedAt(int line, int column) {
    return 'Not saved: line $line, column $column';
  }

  @override
  String get settingsConfigHelp =>
      'jj only writes a file it can read back. Fix the marked spot, or Revert to the saved file.';

  @override
  String get settingsConfigShow => 'Show';

  @override
  String get settingsConfigKey => '⌘S saves';

  @override
  String get settingsConfigRevert => 'Revert';

  @override
  String get settingsConfigSave => 'Save';

  @override
  String settingsConfigDiscardTitle(String file) {
    return 'Discard your edits to $file?';
  }

  @override
  String get settingsConfigDiscardBody => 'The file stays as you last saved it.';

  @override
  String get settingsConfigDiscardConfirm => 'Discard edits';

  @override
  String get settingsHistory => 'History';

  @override
  String get settingsViewState => 'View state';

  @override
  String get settingsResetViewState => 'Reset view state';

  @override
  String get settingsResetViewStateHint => 'Clears the files marked Viewed and the stacks you expanded or collapsed.';

  @override
  String get settingsResetViewStateButton => 'Reset';

  @override
  String get settingsTrunk => 'Trunk';

  @override
  String get settingsTrunkDefault => 'jj’s default';

  @override
  String get settingsTrunkCustom => 'Custom trunk';

  @override
  String get settingsTrunkCustomEllipsis => 'Custom…';

  @override
  String get settingsOwnEmail => 'Use a different email here';

  @override
  String get settingsOwnEmailHint => 'For work repositories with their own address.';

  @override
  String get settingsOwnEmailSwitch => 'Use a different email';

  @override
  String get settingsImmutableTitle => 'Immutable commits';

  @override
  String get settingsImmutableSummaryDefault => 'jj’s default (trunk, tags, remote bookmarks you don’t track)';

  @override
  String get settingsImmutableSummaryTrunk => 'trunk';

  @override
  String get settingsImmutableSummaryTags => 'tags';

  @override
  String get settingsImmutableSummaryRemoteBookmarks => 'untracked remote bookmarks';

  @override
  String get settingsImmutableSummaryRemoteTags => 'untracked remote tags';

  @override
  String get settingsImmutableSummaryOthers => 'other people’s changes';

  @override
  String get settingsImmutableSummaryCustom => 'a custom revset';

  @override
  String get settingsImmutableSummaryNone => 'Only root()';

  @override
  String get settingsImmutableIntro =>
      'jj won’t rewrite these commits or anything below them: no edit, describe, squash, rebase or abandon. New change on top and Revert still work. In the graph they’re hatched.';

  @override
  String get settingsImmutableBuiltIn => 'Built in';

  @override
  String get settingsImmutableTrunk => 'Trunk';

  @override
  String settingsImmutableTrunkHint(String trunk) {
    return 'Your main line. trunk() is $trunk, set under History.';
  }

  @override
  String get settingsImmutableTags => 'Tags';

  @override
  String get settingsImmutableTagsHint => 'Released versions.';

  @override
  String get settingsImmutableRemoteBookmarks => 'Remote bookmarks you don’t track';

  @override
  String get settingsImmutableRemoteBookmarksHint => 'Fetched, but not yours to rewrite.';

  @override
  String get settingsImmutableRemoteTags => 'Remote tags you don’t track';

  @override
  String get settingsImmutableRemoteTagsHint => 'Fetched, but not yours to move.';

  @override
  String settingsImmutableTagsNamed(String names) {
    return 'Released versions: $names.';
  }

  @override
  String settingsImmutableChipTag(String name, String symbol) {
    return 'A tag is named $name too. jj reads present($symbol) as the tag.';
  }

  @override
  String settingsImmutableRemoteBookmarksNamed(String names) {
    return 'Fetched, but not yours to rewrite: $names.';
  }

  @override
  String settingsImmutableRemoteTagsNamed(String names) {
    return 'Fetched, but not yours to move: $names.';
  }

  @override
  String get settingsImmutableRemoteTagsNone => 'None in this repository.';

  @override
  String get settingsImmutableNoneHere => 'none here';

  @override
  String settingsImmutableMore(int count) {
    return '$count more';
  }

  @override
  String get settingsImmutableAlso => 'Also immutable';

  @override
  String get settingsImmutableOthers => 'Other people’s changes';

  @override
  String get settingsImmutableOthersHint =>
      'Everything after trunk() that isn’t yours. What’s below them is locked too, your own changes included.';

  @override
  String get settingsImmutableBookmarks => 'Bookmarks';

  @override
  String get settingsImmutableBookmarksHint => 'A release or shared bookmark you never rewrite.';

  @override
  String get settingsImmutableAddBookmark => 'Bookmark…';

  @override
  String get settingsImmutableCustom => 'Custom revset';

  @override
  String get settingsImmutableCustomHint => 'Joined with |. Written once jj resolves it.';

  @override
  String get settingsImmutableResult => 'Result';

  @override
  String settingsImmutableCountSuffix(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'commits are immutable',
      one: 'commit is immutable',
    );
    return '$_temp0';
  }

  @override
  String settingsImmutableRootNote(String root, String flag) {
    return '$root is always immutable. To rewrite one anyway, jj needs $flag.';
  }

  @override
  String get settingsImmutableReset => 'Reset to jj’s default';

  @override
  String syncFetchTooltip(String remotes) {
    return 'Downloads new commits and bookmarks from $remotes; your own changes stay as they are.';
  }

  @override
  String get syncFetchTooltipNoName => 'Downloads new commits and bookmarks; your own changes stay as they are.';

  @override
  String syncFetchChanged(String names, String remote) {
    return '$names changed on $remote';
  }

  @override
  String get syncFetching => 'Fetching…';

  @override
  String syncFetchingPercent(int percent) {
    return 'Fetching… $percent%';
  }

  @override
  String get syncClickToStop => 'Click to stop.';

  @override
  String get syncPushing => 'Pushing…';

  @override
  String get syncFetchStop => 'Stop the fetch';

  @override
  String get syncFetchStopped => 'Fetch stopped';

  @override
  String syncPushTooltip(String remotes) {
    return 'Choose what to push to $remotes';
  }

  @override
  String get syncPushTooltipNoName => 'Choose what to push';

  @override
  String get syncNoRemote => 'No remote';

  @override
  String get syncNoDefaultRemote => 'No default remote to fetch from';

  @override
  String get remotesUnreadable => 'The remotes could not be read';

  @override
  String get syncReloadWaiting => 'Asking the remotes what changed there. Click to stop.';

  @override
  String get syncReloadStop => 'Stop checking the remotes';

  @override
  String get syncReloadStopped => 'Stopped checking the remotes';

  @override
  String syncReloadBookmarksChanged(int count, String remote) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bookmarks',
      one: '1 bookmark',
    );
    return '$_temp0 changed on $remote';
  }

  @override
  String syncReloadTagsChanged(int count, String remote) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tags',
      one: '1 tag',
    );
    return '$_temp0 changed on $remote';
  }

  @override
  String syncReloadBookmarksAndTagsChanged(int bookmarks, int tags, String remote) {
    String _temp0 = intl.Intl.pluralLogic(
      bookmarks,
      locale: localeName,
      other: '$bookmarks bookmarks',
      one: '1 bookmark',
    );
    String _temp1 = intl.Intl.pluralLogic(
      tags,
      locale: localeName,
      other: '$tags tags',
      one: '1 tag',
    );
    return '$_temp0 and $_temp1 changed on $remote';
  }

  @override
  String syncReloadCheckFailed(String remote, String reason) {
    return 'Could not check $remote: $reason';
  }

  @override
  String get syncReloadUpToDate => 'Up to date';

  @override
  String get syncReloadNewOperation => 'The graph is at a new operation';

  @override
  String get syncReloadRemotesChanged => 'The remotes changed';

  @override
  String get syncReloadBoth => 'The graph is at a new operation and the remotes changed';

  @override
  String get syncReloadReadFailedProject => 'Reload could not read the project’s state';

  @override
  String get syncReloadReadFailedRemotes => 'Reload could not read the remotes';

  @override
  String get syncReloadReadFailedBoth => 'Reload could not read the project’s state or the remotes';

  @override
  String toastFetched(int count, String remotes) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Fetched from $remotes · $count bookmarks changed',
      one: 'Fetched from $remotes · 1 bookmark changed',
      zero: 'Fetched from $remotes',
    );
    return '$_temp0';
  }

  @override
  String toastPushed(String names, String remotes) {
    return 'Pushed $names to $remotes';
  }

  @override
  String toastPushedMore(String names, String remotes) {
    return '; $names to $remotes';
  }

  @override
  String toastPushSkippedNew(int count, String kind, String remote) {
    String _temp0 = intl.Intl.selectLogic(
      kind,
      {
        'tag': 'tags',
        'other': 'bookmarks',
      },
    );
    return 'Refusing to create $count new remote $_temp0 on $remote';
  }

  @override
  String toastPushSkippedUntracked(int count, String kind, String remote) {
    String _temp0 = intl.Intl.selectLogic(
      kind,
      {
        'tag': 'tags',
        'other': 'bookmarks',
      },
    );
    return '$count non-tracking remote $_temp0 exist on $remote';
  }

  @override
  String toastPushSkippedConflicted(int count, String kind) {
    String _temp0 = intl.Intl.selectLogic(
      kind,
      {
        'tag': 'tags',
        'other': 'bookmarks',
      },
    );
    return '$count $_temp0 are conflicted';
  }

  @override
  String toastPushSkippedRemoteConflicted(int count, String kind, String remote) {
    String _temp0 = intl.Intl.selectLogic(
      kind,
      {
        'tag': 'tags',
        'other': 'bookmarks',
      },
    );
    return '$count $_temp0 are conflicted on $remote';
  }

  @override
  String toastPushSkippedDeleted(int count, String kind) {
    String _temp0 = intl.Intl.selectLogic(
      kind,
      {
        'tag': 'tags',
        'other': 'bookmarks',
      },
    );
    return 'Refusing to push $count deleted $_temp0';
  }

  @override
  String toastPushSkippedNotReady(int count, String kind, String reasons) {
    String _temp0 = intl.Intl.selectLogic(
      kind,
      {
        'tag': 'tags',
        'other': 'bookmarks',
      },
    );
    return 'Won\'t push $count $_temp0 with a commit that $reasons';
  }

  @override
  String get toastPushReasonNoDescription => 'has no description';

  @override
  String get toastPushReasonNoAuthor => 'has no author and/or committer set';

  @override
  String get toastPushReasonConflicts => 'has conflicts';

  @override
  String get toastPushReasonPrivate => 'is private';

  @override
  String get pushSheetTitle => 'Push';

  @override
  String get pushSheetTo => 'to';

  @override
  String get pushSheetBookmarks => 'BOOKMARKS';

  @override
  String get pushSheetBookmarksAndTags => 'BOOKMARKS AND TAGS';

  @override
  String get pushSheetBare => 'As jj git push';

  @override
  String pushSheetBareTooltip(String kinds, String remotes) {
    String _temp0 = intl.Intl.selectLogic(
      kinds,
      {
        'tag': 'bookmarks and tags',
        'other': 'bookmarks',
      },
    );
    return 'What jj git push sends without options: the $_temp0 you track, on the commits between $remotes and @.';
  }

  @override
  String pushSheetBareTooltipRevset(String kinds, String revset) {
    String _temp0 = intl.Intl.selectLogic(
      kinds,
      {
        'tag': 'bookmarks and tags',
        'other': 'bookmarks',
      },
    );
    return 'What jj git push sends without options: the $_temp0 you track, on the commits in $revset.';
  }

  @override
  String get pushSheetTracked => 'Tracked';

  @override
  String pushSheetTrackedTooltip(String kinds) {
    String _temp0 = intl.Intl.selectLogic(
      kinds,
      {
        'tag': 'bookmark or tag',
        'other': 'bookmark',
      },
    );
    return 'Every $_temp0 you track that has something to send, except the ones you deleted here — also those outside @’s history.';
  }

  @override
  String get pushSheetAll => 'All';

  @override
  String pushSheetAllTooltip(String kinds) {
    String _temp0 = intl.Intl.selectLogic(
      kinds,
      {
        'tag': 'bookmark or tag',
        'other': 'bookmark',
      },
    );
    return 'Every $_temp0 that has something to send, except the ones you deleted here — new ones too, jj tracks them.';
  }

  @override
  String get pushSheetDeleted => 'Deleted';

  @override
  String pushSheetDeletedTooltip(String kinds, String remotes) {
    String _temp0 = intl.Intl.selectLogic(
      kinds,
      {
        'tag': 'bookmarks and tags',
        'other': 'bookmarks',
      },
    );
    return 'Deletes on $remotes the $_temp0 you deleted here (only the ones you track).';
  }

  @override
  String pushSheetNothingToPush(String kinds) {
    String _temp0 = intl.Intl.selectLogic(
      kinds,
      {
        'tag': 'bookmark or tag',
        'other': 'bookmark',
      },
    );
    return 'Nothing to push. Pick a $_temp0.';
  }

  @override
  String pushSheetNothingToPushOrChange(String kinds, String rev) {
    String _temp0 = intl.Intl.selectLogic(
      kinds,
      {
        'tag': 'bookmark or tag',
        'other': 'bookmark',
      },
    );
    return 'Nothing to push. Pick a $_temp0, or push $rev as a new one.';
  }

  @override
  String get pushSheetBehind => 'behind';

  @override
  String get pushSheetDiverged => 'diverged';

  @override
  String pushUntrackedRemoteAhead(String remote, String name) {
    return '$remote’s $name is ahead of yours — there is nothing to push.';
  }

  @override
  String pushUntrackedDiverged(String remote, String name) {
    return '$remote already has a different $name.';
  }

  @override
  String get pushFixBringIn => 'Bring it in';

  @override
  String pushFixBringInAheadTooltip(String name, String remote) {
    return 'Moves your $name forward to $remote’s.';
  }

  @override
  String pushFixBringInDivergedTooltip(String name) {
    return 'Your $name then holds both, as a conflict you resolve in the graph.';
  }

  @override
  String get pushFixRename => 'Rename mine…';

  @override
  String get pushFixRenameTooltip => 'Pushes yours under another name.';

  @override
  String get pushSheetTag => 'TAG';

  @override
  String pushSheetNew(String remote, String commit) {
    return 'new on $remote, at $commit';
  }

  @override
  String pushSheetNewThere(String commit) {
    return 'new, at $commit';
  }

  @override
  String pushSheetDelete(String remote, String commit) {
    return 'delete on $remote, was at $commit';
  }

  @override
  String pushSheetDeleteThere(String commit) {
    return 'delete, was at $commit';
  }

  @override
  String get pushSheetNotSent => 'not sent';

  @override
  String get pushSheetRefused => 'refused';

  @override
  String pushSheetAllowedWith(String flags) {
    return 'Allowed · pushed with $flags';
  }

  @override
  String get pushSheetAllow => 'Allow';

  @override
  String get pushSheetAllowEmptyDescription => 'Allow empty descriptions';

  @override
  String get pushSheetAllowPrivate => 'Allow private commits';

  @override
  String get pushSheetAllowConflicts => 'Allow conflicts';

  @override
  String pushSheetChange(String id) {
    return 'Push $id as a new bookmark';
  }

  @override
  String get pushSheetChangeName => 'Bookmark name';

  @override
  String get pushSheetChangeGenerated =>
      'The name jj generates (templates.git_push_bookmark) — type your own to name it.';

  @override
  String get pushSheetChangeNamed => 'Your name — pushed with --named.';

  @override
  String pushSheetEmptyRemotes(String remotes) {
    return 'Nothing goes to $remotes. jj still runs git push there, which fails, and then the push is not recorded.';
  }

  @override
  String pushSheetEmptyPush(String remotes) {
    return 'One of the pushes sends nothing to $remotes. jj still runs git push there, which fails, and then that push is not recorded.';
  }

  @override
  String get pushSheetSigning =>
      'revsets.git-sign-on-push names commits to sign: the push signs the mutable commits it sends that the revset names and rebases their descendants, so the pushed commit IDs can differ from this preview; immutable commits go out unsigned.';

  @override
  String pushSheetSigningPlan(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Signs $count commits: revsets.git-sign-on-push names them, so the push signs them and rebases their descendants, and the pushed commit IDs can differ from this preview.',
      one: 'Signs 1 commit: revsets.git-sign-on-push names it, so the push signs it and rebases its descendants, and the pushed commit IDs can differ from this preview.',
      zero: 'Signs nothing: revsets.git-sign-on-push names no mutable commit to push.',
    );
    return '$_temp0';
  }

  @override
  String pushSheetSigningSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count commits stay unsigned because they are immutable: the push signs only mutable commits of revsets.git-sign-on-push, and a tag or trunk() makes a commit and its ancestors immutable.',
      one: '1 commit stays unsigned because it is immutable: the push signs only mutable commits of revsets.git-sign-on-push, and a tag or trunk() makes a commit and its ancestors immutable.',
    );
    return '$_temp0';
  }

  @override
  String pushSheetSigningMore(int count) {
    return 'and $count more';
  }

  @override
  String get pushSheetChecked => 'Checked with --dry-run';

  @override
  String get pushSheetChecking => 'Checking…';

  @override
  String get pushSheetRan => 'Ran';

  @override
  String get pushSheetCommand => 'Command';

  @override
  String get pushSheetCancel => 'Cancel';

  @override
  String get pushSheetStop => 'Stop';

  @override
  String get pushStopName => 'Stop the push';

  @override
  String pushStopped(String remotes, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'have',
      one: 'has',
    );
    return 'Push stopped. $remotes may already have taken some bookmarks or tags; jj recorded none of them. A Fetch shows what $remotes $_temp0.';
  }

  @override
  String get pushStoppedNothing => 'Push stopped. Nothing was sent.';

  @override
  String pushStoppedLater(String remotes, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'have',
      one: 'has',
    );
    return 'Push stopped. $remotes may already have taken more bookmarks or tags; jj recorded none of those. A Fetch shows what $remotes $_temp0.';
  }

  @override
  String get pushStoppedLaterNothing => 'Push stopped. Nothing more was sent.';

  @override
  String get pushRemotesChanged =>
      'jj’s default push remotes changed, so nothing was pushed.\nThe Push window shows the new ones.';

  @override
  String leaveTitle(String kind, String operation, int count) {
    String _temp0 = intl.Intl.selectLogic(
      kind,
      {
        'close': 'Close',
        'switchProject': 'Switch',
        'open': 'Open',
        'other': 'Quit',
      },
    );
    String _temp1 = intl.Intl.selectLogic(
      operation,
      {
        'push': 'the push runs',
        'fetch': 'the fetch runs',
        'clone': 'the clone runs',
        'other': 'the project is created',
      },
    );
    String _temp2 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count actions run',
      one: '$_temp1',
    );
    return '$_temp0 while $_temp2?';
  }

  @override
  String leaveFailedTitle(String kind, String operation, int count) {
    String _temp0 = intl.Intl.selectLogic(
      operation,
      {
        'push': 'The push failed.',
        'fetch': 'The fetch failed.',
        'clone': 'The clone failed.',
        'other': 'Creating the project failed.',
      },
    );
    String _temp1 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count actions failed.',
      one: '$_temp0',
    );
    String _temp2 = intl.Intl.selectLogic(
      kind,
      {
        'close': 'Close',
        'switchProject': 'Switch',
        'open': 'Open',
        'other': 'Quit',
      },
    );
    return '$_temp1 $_temp2 anyway?';
  }

  @override
  String leavePushing(String remotes, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'them',
      one: 'it',
    );
    return 'Pushing to $remotes. A stopped push may already have reached $_temp0.';
  }

  @override
  String leaveFetching(String remotes) {
    return 'Fetching from $remotes.';
  }

  @override
  String leaveWaiting(String operation, String remotes, int count) {
    String _temp0 = intl.Intl.selectLogic(
      operation,
      {
        'push': 'Waiting for the push to $remotes…',
        'other': 'Waiting for the fetch from $remotes…',
      },
    );
    String _temp1 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Waiting for $count actions…',
      one: '$_temp0',
    );
    return '$_temp1';
  }

  @override
  String leaveWaitingWork(String operation, String folder) {
    String _temp0 = intl.Intl.selectLogic(
      operation,
      {
        'clone': 'Waiting for the clone into $folder…',
        'other': 'Waiting for $folder to be created…',
      },
    );
    return '$_temp0';
  }

  @override
  String get leaveProgress => 'Progress';

  @override
  String get leaveNothingRecorded => 'jj recorded nothing.';

  @override
  String get leaveCancel => 'Cancel';

  @override
  String leaveStop(String kind) {
    String _temp0 = intl.Intl.selectLogic(
      kind,
      {
        'close': 'Close',
        'switchProject': 'Switch',
        'open': 'Open',
        'other': 'Quit',
      },
    );
    return 'Stop and $_temp0';
  }

  @override
  String leaveWait(String kind) {
    String _temp0 = intl.Intl.selectLogic(
      kind,
      {
        'close': 'Close',
        'switchProject': 'Switch',
        'open': 'Open',
        'other': 'Quit',
      },
    );
    return 'Wait and $_temp0';
  }

  @override
  String get leaveKeepOpen => 'Keep Open';

  @override
  String get leaveRetry => 'Retry';

  @override
  String leaveAnyway(String kind) {
    String _temp0 = intl.Intl.selectLogic(
      kind,
      {
        'close': 'Close',
        'switchProject': 'Switch',
        'open': 'Open',
        'other': 'Quit',
      },
    );
    return '$_temp0 Anyway';
  }

  @override
  String get pushSheetPush => 'Push';

  @override
  String get pushSheetAgain => 'Push again';

  @override
  String get pushSheetNotCreated => 'will not be pushed';

  @override
  String pushSheetCreated(String kind) {
    String _temp0 = intl.Intl.selectLogic(
      kind,
      {
        'tag': 'tag',
        'other': 'bookmark',
      },
    );
    return 'will create a new $_temp0';
  }

  @override
  String pushSheetCreateLabel(String name, String remote, String text) {
    return '$name on $remote, $text';
  }

  @override
  String get pushSheetWaitFetch => 'Waits for the fetch to finish; the preview then reads again.';

  @override
  String get pushSheetDone => 'Done';

  @override
  String pushSheetPushing(String remotes) {
    return 'Pushing to $remotes…';
  }

  @override
  String get pushSheetProgress => 'Pushing';

  @override
  String get pushSheetRecorded => 'The push is recorded, so Undo works as usual.';

  @override
  String get pushSheetNotRecorded => 'Nothing was recorded.';

  @override
  String pushSheetOnlyFirstRecorded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Only the first $count pushes are recorded.',
      one: 'Only the first push is recorded.',
    );
    return '$_temp0';
  }

  @override
  String pushSheetStoppedAtLater(String remote) {
    return 'The push stopped at $remote.';
  }

  @override
  String pushSheetStoppedAt(String remote, String earlier, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'pushes to $earlier are',
      one: 'push to $earlier is',
    );
    return 'The push stopped at $remote. The $_temp0 done.';
  }

  @override
  String pushSheetStoppedAtFirst(String remote) {
    return 'The push stopped at $remote. Nothing was pushed.';
  }

  @override
  String get pushSheetPushed => 'pushed';

  @override
  String pushSheetMovedOn(String remote) {
    return 'moved on $remote';
  }

  @override
  String get pushSheetRejected => 'rejected';

  @override
  String get pushSheetNotReached => 'not pushed';

  @override
  String pushHelpLocalConflicted(String name) {
    return 'Your $name points at more than one commit — like a branch that moved two ways. Point it at one commit first.';
  }

  @override
  String pushHelpRemoteConflicted(String name, String remote) {
    return '$remote’s $name moved two ways since your last fetch. Fetching brings it up to date.';
  }

  @override
  String get pushHelpNoDescription =>
      'jj won’t push a commit without a description (Git: commit message). Describe it first, or allow it.';

  @override
  String get pushHelpNoDescriptionWorkingCopy =>
      'jj won’t push a commit without a description (Git: commit message). @ is your working copy: after a commit jj starts a new, empty change on top, so your work is in its parent.';

  @override
  String get pushHelpNoAuthor =>
      'Git would take your name from user.name and user.email; jj needs them set too (Settings › General).';

  @override
  String get pushHelpConflicts =>
      'jj keeps conflicts inside commits instead of stopping a rebase; resolve them before you share the commit.';

  @override
  String get pushHelpSigning =>
      'Like git commit -S, but at push time: jj signs only what you share, so your local work stays unsigned until then.';

  @override
  String get pushHelpPrivate => 'Your git.private-commits setting keeps this commit off remotes.';

  @override
  String get pushFixFetch => 'Fetch';

  @override
  String toastOpenedUntrackedOne(String name) {
    return '$name isn’t tracked';
  }

  @override
  String toastOpenedUntrackedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count remote bookmarks aren’t tracked',
      one: '$count remote bookmark isn’t tracked',
    );
    return '$_temp0';
  }

  @override
  String get toastUntrackedHelp =>
      'In Git a branch follows its remote counterpart; in jj a local bookmark does so only once you track it — then fetches and pushes keep them together.';

  @override
  String get toastTrack => 'Track';

  @override
  String get toastTrackAll => 'Track all';

  @override
  String get tipUndo => 'Takes back the last operation.';

  @override
  String get tipUndoPicksCleared => 'Switches the whitespace mode back and restores the cleared picks.';

  @override
  String get tipRedo => 'Brings back what the last undo took back.';

  @override
  String get tipRetryFetch => 'Tries again to download new commits and bookmarks from the remotes.';

  @override
  String get tipUpdateStale => 'Brings the files on disk up to date with the repository’s @.';

  @override
  String tipTrackOpened(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Keeps your local bookmarks updated from their remotes on future fetches (Git: upstream tracking).',
      one: 'Keeps your local bookmark updated from the remote on future fetches (Git: upstream tracking).',
    );
    return '$_temp0';
  }

  @override
  String get tipNewOnThis => 'Starts an empty change on top of this one.';

  @override
  String get tipNewHere => 'Starts an empty change on top of the commit this points at.';

  @override
  String get tipEdit => 'Makes this change your working copy, so your edits go into it (Git: checkout).';

  @override
  String get tipAbandon => 'Removes this change; its descendants move onto its parent.';

  @override
  String get tipSquash => 'Moves this change’s work into its parent (Git: squash, fixup).';

  @override
  String get tipDescribe => 'Sets this change’s description (Git: commit --amend).';

  @override
  String get tipSquashWithDescription => 'Moves this change’s work into its parent, with the description written here.';

  @override
  String get tipAbsorb => 'Moves each part of this change into the earlier change that last touched those lines.';

  @override
  String get tipDiscard => 'Sets the picked parts back to the parent’s content (Git: restore).';

  @override
  String get tipCommit =>
      'Puts the picked parts into a change with this description; the rest stays in a new @ (Git: commit).';

  @override
  String get tipCommitAll =>
      'Records all your work under this description and starts a new, empty @ on top (Git: commit).';

  @override
  String get tipSplit => 'Splits the picked parts off into a change of their own, with this description.';

  @override
  String get tipRestoreOperation =>
      'Sets the whole repository back to how it was after this operation; you can undo that too.';

  @override
  String get tipShowOperation => 'Lists what this operation changed.';

  @override
  String get tipAddRemote => 'Adds a repository under a name, to fetch from and push to.';

  @override
  String get tipTrackBookmark =>
      'Makes a local bookmark of this name follow this remote one: a fetch moves it (Git: upstream tracking).';

  @override
  String get tipTrackTag => 'Makes a local tag of this name follow this remote one: a fetch moves it.';

  @override
  String get tipUntrackBookmark =>
      'Stops keeping your local bookmark in step with this remote one; both stay where they are.';

  @override
  String get tipUntrackTag => 'Stops keeping your local tag in step with this remote one; both stay where they are.';

  @override
  String get tipDeleteBookmark => 'Deletes the bookmark; its commit stays (Git: delete a branch).';

  @override
  String get tipDeleteTag => 'Deletes the tag; its commit stays.';

  @override
  String tipPushNotCreated(String name, String remote) {
    return '$name isn’t on $remote yet, and jj doesn’t create it there by itself. Pick this line to create it there.';
  }

  @override
  String tipPushCreated(String name, String remote) {
    return 'Push creates $name on $remote. From then on jj git push keeps it up to date there too.';
  }

  @override
  String get tipPushFixFetch => 'Downloads the remote’s current state, so jj sees what changed there.';

  @override
  String tipPushRemoteDefault(String remote) {
    return 'Pushes to $remote, a default remote.';
  }

  @override
  String tipPushRemoteExtra(String remote) {
    return 'Pushes to $remote too.';
  }

  @override
  String get tipPushAllowEmptyDescription => 'Pushes commits without a description anyway.';

  @override
  String get tipPushAllowPrivate => 'Pushes private commits anyway.';

  @override
  String get tipPushAllowConflicts => 'Pushes commits with conflicts anyway.';

  @override
  String get tipClone => 'Copies the remote repository into the folder and opens it as a project (Git: clone).';

  @override
  String get tipLogVariant => 'Shows these changes in the graph.';

  @override
  String get tipFilter => 'Shows only the changes this filter matches.';
}
