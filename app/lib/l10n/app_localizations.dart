import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// Headline of the main window when the app's boot failed; the error text follows.
  ///
  /// In en, this message translates to:
  /// **'Zanshin could not start.'**
  String get bootFailed;

  /// Splash status line while the settings load.
  ///
  /// In en, this message translates to:
  /// **'Loading settings…'**
  String get bootLoadingSettings;

  /// Splash status line while the login shell's environment is read.
  ///
  /// In en, this message translates to:
  /// **'Reading the shell environment…'**
  String get bootReadingShell;

  /// Splash status line while the first window starts.
  ///
  /// In en, this message translates to:
  /// **'Starting Zanshin…'**
  String get bootStarting;

  /// Tagline under the logo on the splash card, in capitals.
  ///
  /// In en, this message translates to:
  /// **'JUJUTSU CLIENT'**
  String get splashTagline;

  /// The app's version line (splash footer, Projects sidebar).
  ///
  /// In en, this message translates to:
  /// **'{version} · Build {build}'**
  String versionBuild(String version, String build);

  /// The jj-lib version line in the Projects sidebar; jj-lib is the library's name.
  ///
  /// In en, this message translates to:
  /// **'jj-lib {version}'**
  String jjLibVersion(String version);

  /// Title of the Projects window (window title and header), and its sidebar navigation row.
  ///
  /// In en, this message translates to:
  /// **'Projects'**
  String get projectsTitle;

  /// Tooltip of the Settings… row in the Projects sidebar: Command-comma opens the tab shown last.
  ///
  /// In en, this message translates to:
  /// **'Settings — ⌘, (the tab shown last)'**
  String get projectsSettingsTooltip;

  /// Opens the Settings window (Projects sidebar row, Project menu item).
  ///
  /// In en, this message translates to:
  /// **'Settings…'**
  String get settingsEllipsis;

  /// Placeholder of the Projects window's search field.
  ///
  /// In en, this message translates to:
  /// **'Search projects, paths…'**
  String get projectsSearchPlaceholder;

  /// Button that adds a directory to the Projects list.
  ///
  /// In en, this message translates to:
  /// **'Add folder'**
  String get projectsAddDirectory;

  /// Confirm button of the folder picker opened by Add folder.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get projectsAddPrompt;

  /// Button that opens the clone form in the Projects window.
  ///
  /// In en, this message translates to:
  /// **'Clone…'**
  String get projectsClone;

  /// Button and name field that create a new group in the Projects list.
  ///
  /// In en, this message translates to:
  /// **'New group'**
  String get projectsNewGroup;

  /// Title of the dialog when a project's or an added folder does not exist.
  ///
  /// In en, this message translates to:
  /// **'{path} does not exist.'**
  String projectsPathMissing(String path);

  /// Title of the dialog when converting a Git repository to jj failed.
  ///
  /// In en, this message translates to:
  /// **'Conversion failed'**
  String get projectsConversionFailed;

  /// Title of the dialog when creating a jj repository failed.
  ///
  /// In en, this message translates to:
  /// **'Creating a repository failed'**
  String get projectsInitFailed;

  /// Title of the dialog when a clone failed.
  ///
  /// In en, this message translates to:
  /// **'Clone failed'**
  String get projectsCloneFailed;

  /// Title of the dialog when a project could not be opened.
  ///
  /// In en, this message translates to:
  /// **'Could not open {name}'**
  String projectsOpenFailed(String name);

  /// The only button of a failure's dialog in the Projects window: closes it.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get projectsFailureOk;

  /// Title of the toast with the warnings of a conversion that succeeded.
  ///
  /// In en, this message translates to:
  /// **'Converted {name}'**
  String projectsConverted(String name);

  /// Title of the toast with the warnings of a repository creation that succeeded.
  ///
  /// In en, this message translates to:
  /// **'Created a repository in {name}'**
  String projectsCreated(String name);

  /// Title of the toast with the warnings of a clone that succeeded.
  ///
  /// In en, this message translates to:
  /// **'Cloned {name}'**
  String projectsCloned(String name);

  /// Confirmation title before a group is deleted.
  ///
  /// In en, this message translates to:
  /// **'Delete the group {name}?'**
  String deleteGroupTitle(String name);

  /// Row menu item and confirm button that delete a group.
  ///
  /// In en, this message translates to:
  /// **'Delete group'**
  String get deleteGroup;

  /// Confirmation body before a group is deleted.
  ///
  /// In en, this message translates to:
  /// **'Its projects and groups take its place; nothing leaves the list.'**
  String get deleteGroupBody;

  /// Confirmation title before a project is removed from the list.
  ///
  /// In en, this message translates to:
  /// **'Remove {name} from the list?'**
  String removeProjectTitle(String name);

  /// Confirm button that removes a project from the list.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get removeProjectConfirm;

  /// Confirmation body before a project is removed; the path is shown in monospace.
  ///
  /// In en, this message translates to:
  /// **'{path} stays on disk; only the list forgets it.'**
  String removeProjectBody(String path);

  /// The leave sheet's line for a running clone, before the Projects window closes or the app quits; the URL and the folder are shown in monospace.
  ///
  /// In en, this message translates to:
  /// **'{url} into {folder}'**
  String projectsCloseCloneBody(String url, String folder);

  /// Placeholder and name of the clone form's URL field.
  ///
  /// In en, this message translates to:
  /// **'Repository URL'**
  String get cloneUrl;

  /// Placeholder and name of the clone form's destination field.
  ///
  /// In en, this message translates to:
  /// **'Destination'**
  String get cloneDestination;

  /// Clone form button that picks the destination's parent folder.
  ///
  /// In en, this message translates to:
  /// **'Choose…'**
  String get cloneChoose;

  /// Confirm button of the folder picker for the clone destination.
  ///
  /// In en, this message translates to:
  /// **'Choose'**
  String get cloneChoosePrompt;

  /// Clone form button that closes the form, or stops the running clone.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cloneCancel;

  /// VoiceOver name of the clone form's progress bar while a clone runs.
  ///
  /// In en, this message translates to:
  /// **'Cloning'**
  String get cloneProgress;

  /// Clone form button that runs the clone, and its tooltip title.
  ///
  /// In en, this message translates to:
  /// **'Clone'**
  String get cloneSubmit;

  /// Offer to convert a Git repository; jj is the version control system's name.
  ///
  /// In en, this message translates to:
  /// **'Convert {name} to a jj repository?'**
  String convertTitle(String name);

  /// Confirm button of the convert offer.
  ///
  /// In en, this message translates to:
  /// **'Convert'**
  String get convertConfirm;

  /// Body of the convert offer; the path is shown in monospace.
  ///
  /// In en, this message translates to:
  /// **'{path} stays a Git repository; jj joins it and shares its working copy.'**
  String convertBody(String path);

  /// Body of the convert offer for a folder inside a Git repository; the paths are shown in monospace.
  ///
  /// In en, this message translates to:
  /// **'{inside} lies inside the Git repository at {path}. It stays a Git repository; jj joins it and shares its working copy.'**
  String convertBodyInside(String inside, String path);

  /// Offer to create a jj repository in a plain folder.
  ///
  /// In en, this message translates to:
  /// **'Create a jj repository in {name}?'**
  String initTitle(String name);

  /// Confirm button of the create offer.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get initConfirm;

  /// Body of the create offer; the path is shown in monospace, .jj is a folder name.
  ///
  /// In en, this message translates to:
  /// **'{path} becomes a jj repository, its Git store inside .jj.'**
  String initBody(String path);

  /// Offer to add the jj repository around a chosen folder.
  ///
  /// In en, this message translates to:
  /// **'Add the enclosing repository {name}?'**
  String enclosingTitle(String name);

  /// Confirm button of the enclosing-repository offer.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get enclosingConfirm;

  /// Body of the enclosing-repository offer; the paths are shown in monospace.
  ///
  /// In en, this message translates to:
  /// **'{inside} lies inside the jj repository at {path}.'**
  String enclosingBody(String inside, String path);

  /// Caption over the jj identity in the Projects sidebar footer (shown in capitals).
  ///
  /// In en, this message translates to:
  /// **'Identity'**
  String get identityCaption;

  /// Link that opens the identity settings.
  ///
  /// In en, this message translates to:
  /// **'Set identity…'**
  String get setIdentity;

  /// Hint shown while a folder is dragged over the Projects window.
  ///
  /// In en, this message translates to:
  /// **'Drop to add folder'**
  String get dropToAddDirectory;

  /// VoiceOver name of the projects tree.
  ///
  /// In en, this message translates to:
  /// **'Projects'**
  String get treeLabel;

  /// The projects tree with no projects.
  ///
  /// In en, this message translates to:
  /// **'No projects yet. Add a folder or drop one here.'**
  String get treeEmpty;

  /// The projects tree when the search matches nothing.
  ///
  /// In en, this message translates to:
  /// **'No projects match “{query}”'**
  String treeNoResults(String query);

  /// Drag ghost while no valid drop place is under the pointer.
  ///
  /// In en, this message translates to:
  /// **'Drop between rows or on a group'**
  String get treeDropHint;

  /// Drag ghost for a drop at the top level of the list.
  ///
  /// In en, this message translates to:
  /// **'To the top level'**
  String get treeTopLevel;

  /// Drag ghost for a drop into a group.
  ///
  /// In en, this message translates to:
  /// **'Into {name}'**
  String treeInto(String name);

  /// Name of the field that renames a group.
  ///
  /// In en, this message translates to:
  /// **'Rename group'**
  String get renameGroup;

  /// Placeholder of the group name field.
  ///
  /// In en, this message translates to:
  /// **'Group name'**
  String get groupNamePlaceholder;

  /// A group row's count: its projects, then its own groups when it holds any.
  ///
  /// In en, this message translates to:
  /// **'{projects}{groups, plural, =0{} =1{ · 1 group} other{ · {groups} groups}}'**
  String groupCount(int projects, int groups);

  /// Marks the open project: a project row's VoiceOver value and its badge (shown in capitals).
  ///
  /// In en, this message translates to:
  /// **'open'**
  String get projectOpen;

  /// Project row menu item that opens the project.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get menuOpen;

  /// Project row menu item that shows the folder in Finder.
  ///
  /// In en, this message translates to:
  /// **'Reveal in Finder'**
  String get menuRevealInFinder;

  /// Project row menu item that removes the project from the list.
  ///
  /// In en, this message translates to:
  /// **'Remove from list'**
  String get menuRemoveFromList;

  /// Group row menu item that renames the group.
  ///
  /// In en, this message translates to:
  /// **'Rename…'**
  String get menuRename;

  /// Row menu submenu that moves the row into a group.
  ///
  /// In en, this message translates to:
  /// **'Move to group'**
  String get menuMoveToGroup;

  /// Move to group submenu item for the top level of the list.
  ///
  /// In en, this message translates to:
  /// **'Top level'**
  String get menuTopLevel;

  /// Move to group submenu item that moves the row into a new group.
  ///
  /// In en, this message translates to:
  /// **'New group…'**
  String get menuNewGroup;

  /// Tooltip of a row's menu button.
  ///
  /// In en, this message translates to:
  /// **'More…'**
  String get moreTooltip;

  /// VoiceOver name of a row's menu button.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get moreLabel;

  /// Project status: no uncommitted changes.
  ///
  /// In en, this message translates to:
  /// **'clean'**
  String get statusClean;

  /// Project status: the working copy has changes.
  ///
  /// In en, this message translates to:
  /// **'uncommitted changes'**
  String get statusDirty;

  /// Project status: the working copy has a conflict.
  ///
  /// In en, this message translates to:
  /// **'conflict'**
  String get statusConflict;

  /// Project status: the project's folder is gone.
  ///
  /// In en, this message translates to:
  /// **'path missing'**
  String get statusMissing;

  /// Project status: jj's working copy is stale.
  ///
  /// In en, this message translates to:
  /// **'working copy is stale'**
  String get statusStale;

  /// Project status: local commits not on the remote.
  ///
  /// In en, this message translates to:
  /// **'ahead of remote'**
  String get statusAhead;

  /// Project status: remote commits not fetched.
  ///
  /// In en, this message translates to:
  /// **'behind remote'**
  String get statusBehind;

  /// Project status: local and remote have both moved.
  ///
  /// In en, this message translates to:
  /// **'diverged'**
  String get statusDiverged;

  /// Project status: a fetch or push runs.
  ///
  /// In en, this message translates to:
  /// **'fetching or pushing'**
  String get statusSyncing;

  /// When a project was last opened, an operation ran or a message came: under a minute ago. VoiceOver speaks it too.
  ///
  /// In en, this message translates to:
  /// **'now'**
  String get lastOpenedNow;

  /// When a project was last opened: minutes ago, abbreviated.
  ///
  /// In en, this message translates to:
  /// **'{n}m ago'**
  String lastOpenedMinutes(int n);

  /// When a project was last opened: hours ago, abbreviated.
  ///
  /// In en, this message translates to:
  /// **'{n}h ago'**
  String lastOpenedHours(int n);

  /// When a project was last opened, an operation ran or a message came: the calendar day before. VoiceOver speaks it too.
  ///
  /// In en, this message translates to:
  /// **'yesterday'**
  String get lastOpenedYesterday;

  /// When a project was last opened: days ago, abbreviated.
  ///
  /// In en, this message translates to:
  /// **'{n}d ago'**
  String lastOpenedDays(int n);

  /// When a project was last opened: weeks ago, abbreviated.
  ///
  /// In en, this message translates to:
  /// **'{n}w ago'**
  String lastOpenedWeeks(int n);

  /// When a project was last opened: months ago, abbreviated.
  ///
  /// In en, this message translates to:
  /// **'{n}mo ago'**
  String lastOpenedMonths(int n);

  /// When a project was last opened: years ago, abbreviated.
  ///
  /// In en, this message translates to:
  /// **'{n}y ago'**
  String lastOpenedYears(int n);

  /// Project menu heading over the recent projects.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get capsuleRecent;

  /// Project menu item that opens the Projects window.
  ///
  /// In en, this message translates to:
  /// **'All Projects…'**
  String get capsuleAllProjects;

  /// Project menu item that opens the project's settings.
  ///
  /// In en, this message translates to:
  /// **'Project Settings…'**
  String get capsuleProjectSettings;

  /// VoiceOver name of the Project menu.
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get capsuleMenuLabel;

  /// VoiceOver name of the rail of panel buttons.
  ///
  /// In en, this message translates to:
  /// **'Panels'**
  String get railLabel;

  /// VoiceOver name of the top bar's view island.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get topBarView;

  /// VoiceOver name of the pinned panel's resize edge.
  ///
  /// In en, this message translates to:
  /// **'Panel width'**
  String get panelWidth;

  /// Button that closes the pinned panel.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get panelClose;

  /// The bell bottom left, its callout's and its list's title: every message since the app started.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationsTitle;

  /// Notifications list: button that empties it.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get notificationsClear;

  /// Notifications list: button that shows every line of a message folded to two.
  ///
  /// In en, this message translates to:
  /// **'Show more'**
  String get notificationsShowMore;

  /// Notifications list: button that folds a message to two lines again.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get notificationsShowLess;

  /// Notifications list, after a message's time, for VoiceOver: how often the same failure was reported since the list was last cleared. Said from 2; notificationsTimesShort is what shows.
  ///
  /// In en, this message translates to:
  /// **'Happened {count} times'**
  String notificationsTimes(int count);

  /// Notifications list, after a message's time: how often the same failure was reported since the list was last cleared. Shown from 2; it shares one narrow line with the row's buttons.
  ///
  /// In en, this message translates to:
  /// **'{count}×'**
  String notificationsTimesShort(int count);

  /// Notifications callout: how many messages it leaves out; a click pins the list.
  ///
  /// In en, this message translates to:
  /// **'+{count} more'**
  String notificationsMore(int count);

  /// Notifications list, unfolded row of a Fetch or a Reload: after the first 20 lines that name a changed bookmark or tag, how many it leaves out.
  ///
  /// In en, this message translates to:
  /// **'… and {count} more'**
  String notificationsMoreNames(int count);

  /// Notifications list, row of a Fetch or a Reload:VoiceOver's name for the lines that name the changed bookmarks and tags, when they scroll sideways.
  ///
  /// In en, this message translates to:
  /// **'Changed bookmarks and tags'**
  String get notificationsNames;

  /// Notifications list without a message.
  ///
  /// In en, this message translates to:
  /// **'No messages yet. Short messages that pop up while you work are kept here until you quit Zanshin.'**
  String get notificationsEmpty;

  /// Title of the error card when the commit graph failed to load; also why actions are disabled meanwhile.
  ///
  /// In en, this message translates to:
  /// **'The graph could not be loaded'**
  String get graphLoadFailed;

  /// Title of the error card when jj cannot read a template in its config; jj and config are jj's terms.
  ///
  /// In en, this message translates to:
  /// **'A setting in your jj config is broken'**
  String get graphSettingBroken;

  /// Error card: what a broken template means; setting is the name of the jj setting.
  ///
  /// In en, this message translates to:
  /// **'jj can’t read {setting}, so it refuses every command in this repository. Your changes are safe.'**
  String graphTemplateFault(String setting);

  /// Title of the error card when jj cannot read one of its config files; jj and config are jj's terms.
  ///
  /// In en, this message translates to:
  /// **'A jj config file is broken'**
  String get graphFileBroken;

  /// Error card: what a broken config file means; the file's path stands below jj's message.
  ///
  /// In en, this message translates to:
  /// **'jj can’t read this file, so it refuses every command in this repository. Your changes are safe.'**
  String get graphFileFault;

  /// Error card: the setting that made the graph's load fail; setting is the name of the jj setting.
  ///
  /// In en, this message translates to:
  /// **'jj can’t use the setting {setting}.'**
  String graphSettingFault(String setting);

  /// Title of the error card when the graph's search fails and no graph shows yet; the search's text and jj's reason stand below.
  ///
  /// In en, this message translates to:
  /// **'This search fails'**
  String get graphSearchFails;

  /// Button of the error card for a failing search: leads to the search field, or to the jj log Configurations window for a saved configuration.
  ///
  /// In en, this message translates to:
  /// **'Edit search'**
  String get graphEditSearch;

  /// VoiceOver's name for the drawn lines in a jj error message, the source line with a marker under the faulty part, when they scroll sideways: in the graph's error card and the notifications list.
  ///
  /// In en, this message translates to:
  /// **'Diagram'**
  String get jjDiagram;

  /// Button of the graph's error card and of a failure's dialog in the Projects window: opens the broken jj config file, or the one that holds the broken setting, in Settings.
  ///
  /// In en, this message translates to:
  /// **'Open config file'**
  String get openConfigFile;

  /// Tooltip of the top bar's Reload button and of Reload in the out-of-date notice (the View menu's Reload), shown beside its shortcut ⌘R.
  ///
  /// In en, this message translates to:
  /// **'Reads the project and the graph again and asks the remotes what changed there. Downloads nothing.'**
  String get graphReloadTooltip;

  /// Button that loads the graph again.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get graphRetry;

  /// Caption when the graph's revset matches nothing; revset is jj's term.
  ///
  /// In en, this message translates to:
  /// **'No changes match this revset.'**
  String get graphEmpty;

  /// VoiceOver label of the minimap: the whole graph in miniature beside the graph, with the visible part marked.
  ///
  /// In en, this message translates to:
  /// **'Minimap'**
  String get graphMinimap;

  /// The stale-working-copy notice's sentence; stale is jj's term.
  ///
  /// In en, this message translates to:
  /// **'Working copy is stale'**
  String get staleTitle;

  /// The notice shown when live updates failed: the watcher reported an error, so the graph may miss a change.
  ///
  /// In en, this message translates to:
  /// **'The graph may be out of date'**
  String get outOfDateTitle;

  /// The out-of-date notice's detail after its title and a dot: why the graph may be out of date.
  ///
  /// In en, this message translates to:
  /// **'live updates missed a change'**
  String get outOfDateDetail;

  /// The out-of-date notice's button: reads the project and the graph again, as View › Reload (⌘R).
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get outOfDateReload;

  /// Button that updates the stale working copy.
  ///
  /// In en, this message translates to:
  /// **'Update working copy'**
  String get staleUpdate;

  /// Button that copies the jj command to the clipboard.
  ///
  /// In en, this message translates to:
  /// **'Copy — {command}'**
  String staleCopy(String command);

  /// Day label for today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get dayToday;

  /// Day label for yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get dayYesterday;

  /// A card's commit time: under a minute ago.
  ///
  /// In en, this message translates to:
  /// **'now'**
  String get relativeNow;

  /// A card's commit time: minutes ago, abbreviated.
  ///
  /// In en, this message translates to:
  /// **'{n}m'**
  String relativeMinutes(int n);

  /// A card's commit time: hours ago, abbreviated.
  ///
  /// In en, this message translates to:
  /// **'{n}h'**
  String relativeHours(int n);

  /// A card's commit time: days ago, abbreviated.
  ///
  /// In en, this message translates to:
  /// **'{n}d'**
  String relativeDays(int n);

  /// An abbreviated time as VoiceOver speaks it: minutes ago.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 minute ago} other{{n} minutes ago}}'**
  String spokenMinutesAgo(int n);

  /// An abbreviated time as VoiceOver speaks it: hours ago.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 hour ago} other{{n} hours ago}}'**
  String spokenHoursAgo(int n);

  /// An abbreviated time as VoiceOver speaks it: days ago.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 day ago} other{{n} days ago}}'**
  String spokenDaysAgo(int n);

  /// An abbreviated time as VoiceOver speaks it: weeks ago.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 week ago} other{{n} weeks ago}}'**
  String spokenWeeksAgo(int n);

  /// An abbreviated time as VoiceOver speaks it: months ago.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 month ago} other{{n} months ago}}'**
  String spokenMonthsAgo(int n);

  /// An abbreviated time as VoiceOver speaks it: years ago.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 year ago} other{{n} years ago}}'**
  String spokenYearsAgo(int n);

  /// VoiceOver: the card is our workspace's working copy.
  ///
  /// In en, this message translates to:
  /// **'Working copy'**
  String get cardWorkingCopy;

  /// VoiceOver: the card is the working copy of our workspace, named.
  ///
  /// In en, this message translates to:
  /// **'Working copy of {name}'**
  String cardWorkingCopyOf(String name);

  /// VoiceOver: the card is the working copy of other workspaces (comma-separated names).
  ///
  /// In en, this message translates to:
  /// **'working copy of {names}'**
  String cardOtherWorkingCopy(String names);

  /// VoiceOver: the commit is immutable.
  ///
  /// In en, this message translates to:
  /// **'Immutable'**
  String get cardImmutable;

  /// VoiceOver: the commit has no description.
  ///
  /// In en, this message translates to:
  /// **'no description'**
  String get cardNoDescription;

  /// The commit changes no files (card flag and VoiceOver).
  ///
  /// In en, this message translates to:
  /// **'empty'**
  String get cardEmpty;

  /// VoiceOver: the commit has a conflict.
  ///
  /// In en, this message translates to:
  /// **'conflict'**
  String get cardConflict;

  /// VoiceOver: the commit is a merge.
  ///
  /// In en, this message translates to:
  /// **'merge'**
  String get cardMerge;

  /// VoiceOver: the commit is hidden.
  ///
  /// In en, this message translates to:
  /// **'hidden'**
  String get cardHidden;

  /// VoiceOver: the change is divergent.
  ///
  /// In en, this message translates to:
  /// **'divergent'**
  String get cardDivergent;

  /// VoiceOver name of a card's menu.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get cardActions;

  /// VoiceOver custom action that opens a card's bookmark popover, which creates a bookmark or moves one there.
  ///
  /// In en, this message translates to:
  /// **'Create or move a bookmark here'**
  String get cardAddBookmark;

  /// Tooltip of the tag circle a card without tags shows on hover, and the VoiceOver custom action that opens its tag popover.
  ///
  /// In en, this message translates to:
  /// **'Create or move a tag here'**
  String get cardAddTag;

  /// VoiceOver custom action listing a card's bookmarks (comma-separated).
  ///
  /// In en, this message translates to:
  /// **'Bookmarks: {names}'**
  String cardBookmarks(String names);

  /// VoiceOver custom action that opens the menu (as a right-click does) of a graph card, of an inspector bookmark or tag chip, of a file or folder in the inspector's file list, and of a parent in the inspector, in the shown graph or not.
  ///
  /// In en, this message translates to:
  /// **'Show menu'**
  String get cardShowMenu;

  /// Tooltip over a card's tag pill and the VoiceOver custom action that opens its tag popover; names comma-separated.
  ///
  /// In en, this message translates to:
  /// **'Tags: {names}'**
  String cardTags(String names);

  /// The eyebrow of an immutable change's hover card (shown in caps).
  ///
  /// In en, this message translates to:
  /// **'Immutable'**
  String get peekImmutable;

  /// The hover card's eyebrow once the reason is known: the caps label, then jj's revset term verbatim.
  ///
  /// In en, this message translates to:
  /// **'{label} · {reason}'**
  String peekImmutableReason(String label, String reason);

  /// The hover card's hint line on a mutable change; 'jj edit' is jj's command.
  ///
  /// In en, this message translates to:
  /// **'Click: select · Double-click: jj edit'**
  String get peekHintMutable;

  /// The hover card's hint line on an immutable change.
  ///
  /// In en, this message translates to:
  /// **'Click: select'**
  String get peekHintImmutable;

  /// The hover card's hint line on the working copy (@).
  ///
  /// In en, this message translates to:
  /// **'Working copy (@) · Click: select'**
  String get peekHintWorkingCopy;

  /// The @ pill's label: it scrolls to the working copy.
  ///
  /// In en, this message translates to:
  /// **'Working copy'**
  String get atPillLabel;

  /// Tooltip of the @ pill.
  ///
  /// In en, this message translates to:
  /// **'Scroll to the working copy'**
  String get atPillTooltip;

  /// VoiceOver label of the @ pill: where the working copy lies (up, down, left, right).
  ///
  /// In en, this message translates to:
  /// **'{direction, select, up{Working copy, above} down{Working copy, below} left{Working copy, left} other{Working copy, right}}'**
  String atPillSemantics(String direction);

  /// The top bar's count while the graph shows fewer than all changes; shown is the bold number of changes shown, total the number of all changes.
  ///
  /// In en, this message translates to:
  /// **'{shown} of {total}'**
  String graphCountFiltered(String shown, int total);

  /// The top bar's count while the graph shows every change (or before the total is known); number is the bold count.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{number} change} other{{number} changes}}'**
  String graphCountAll(int count, String number);

  /// Tooltip of the top bar's count: changes shown out of all changes.
  ///
  /// In en, this message translates to:
  /// **'{total, plural, =1{{shown} of 1 change shown} other{{shown} of {total} changes shown}}'**
  String graphCountTooltip(int shown, int total);

  /// The top bar's button (and its popover's VoiceOver name) with the graph's view options.
  ///
  /// In en, this message translates to:
  /// **'View options'**
  String get graphViewOptions;

  /// Heading of the View options popover (shown in caps).
  ///
  /// In en, this message translates to:
  /// **'View options'**
  String get graphViewTitle;

  /// View options row: the graph's layout mode.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get graphLayout;

  /// Layout segment: rows follow commit time.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get graphLayoutFree;

  /// Tooltip of the Free layout segment.
  ///
  /// In en, this message translates to:
  /// **'Rows follow commit time'**
  String get graphLayoutFreeTooltip;

  /// Layout segment: rows are the dependency depth.
  ///
  /// In en, this message translates to:
  /// **'Compact'**
  String get graphLayoutCompact;

  /// Tooltip of the Compact layout segment.
  ///
  /// In en, this message translates to:
  /// **'Rows = dependency depth'**
  String get graphLayoutCompactTooltip;

  /// View options row: detailed (taller) commit cards.
  ///
  /// In en, this message translates to:
  /// **'Detailed cards'**
  String get graphDetailedCards;

  /// View options row: group linear runs of changes into stack cards.
  ///
  /// In en, this message translates to:
  /// **'Group stacks'**
  String get graphGroupStacks;

  /// Tooltip of the Group stacks row.
  ///
  /// In en, this message translates to:
  /// **'Collapse linear runs of changes into one stack card'**
  String get graphGroupStacksTooltip;

  /// A stack card's VoiceOver label: its member count, its newest member's subject and its change-id range (oldest‥newest).
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 change} other{{n} changes}}, {subject}, {range}'**
  String stackLabel(int n, String subject, String range);

  /// The hint at the bottom of a stack card's member list.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{Click to expand 1 change} other{Click to expand {n} changes}}'**
  String stackExpandHint(int n);

  /// Tooltip of the button on an expanded run's bracket that folds it back into a stack card.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{Collapse 1 change into a stack} other{Collapse {n} changes into a stack}}'**
  String stackCollapseTooltip(int n);

  /// Label beside an end stub under a card whose parent is outside the revset; shown after a tilde ("~ elided"), as jj's log says.
  ///
  /// In en, this message translates to:
  /// **'elided'**
  String get gapElided;

  /// Title of the gap callout on a dashed edge: the revset skips commits between the two changes.
  ///
  /// In en, this message translates to:
  /// **'Commits elided between these changes'**
  String get gapTitleIndirect;

  /// Title of the gap callout when the change's only parent is hidden and is itself a merge.
  ///
  /// In en, this message translates to:
  /// **'An elided merge sits below this change'**
  String get gapTitleHiddenMerge;

  /// Title of the gap callout on an end stub: a parent has no ancestor in the revset.
  ///
  /// In en, this message translates to:
  /// **'History continues outside this revset'**
  String get gapTitleMissing;

  /// Gap callout, the middle line of the chain on a dashed edge.
  ///
  /// In en, this message translates to:
  /// **'Elided commits'**
  String get gapHiddenCommits;

  /// Gap callout, the middle line of the chain on an end stub.
  ///
  /// In en, this message translates to:
  /// **'Older history not shown'**
  String get gapOlderHistory;

  /// Gap callout: beside the id of a parent the revset does not include.
  ///
  /// In en, this message translates to:
  /// **'parent, not in revset'**
  String get gapParentNotInRevset;

  /// Gap callout description on a dashed edge.
  ///
  /// In en, this message translates to:
  /// **'The dashed edge skips commits the revset doesn’t include and links to the nearest visible ancestor.'**
  String get gapDescIndirect;

  /// Gap callout description on a hidden merge.
  ///
  /// In en, this message translates to:
  /// **'The only parent is elided and is itself a merge, so the gap leads to two visible ancestors.'**
  String get gapDescHiddenMerge;

  /// Gap callout description on an end stub.
  ///
  /// In en, this message translates to:
  /// **'No ancestor reached through this parent is part of the current revset.'**
  String get gapDescMissing;

  /// Gap callout button: switches the graph to the revset and centres on the gap's hidden commits.
  ///
  /// In en, this message translates to:
  /// **'Show in {revset}'**
  String gapShowIn(String revset);

  /// Hint beside the gap callout's button.
  ///
  /// In en, this message translates to:
  /// **'switches revset · centers here'**
  String get gapShowInHint;

  /// The top bar's gap legend chip: how many gaps the revset leaves in the history.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 gap} other{{n} gaps}}'**
  String gapCount(int n);

  /// Title of the gap legend popover.
  ///
  /// In en, this message translates to:
  /// **'This revset leaves out part of the history'**
  String get gapLegendTitle;

  /// Gap legend row name: a solid edge.
  ///
  /// In en, this message translates to:
  /// **'Solid'**
  String get gapLegendSolid;

  /// Gap legend: what a solid edge means.
  ///
  /// In en, this message translates to:
  /// **'direct parent'**
  String get gapLegendSolidText;

  /// Gap legend row name: a dashed edge.
  ///
  /// In en, this message translates to:
  /// **'Dashed'**
  String get gapLegendDashed;

  /// Gap legend: what a dashed edge means.
  ///
  /// In en, this message translates to:
  /// **'commits in between are elided'**
  String get gapLegendDashedText;

  /// Gap legend row name: an end stub.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get gapLegendEnd;

  /// Gap legend: what an end stub means.
  ///
  /// In en, this message translates to:
  /// **'older history isn’t in the revset'**
  String get gapLegendEndText;

  /// Gap legend: how many times a kind occurs.
  ///
  /// In en, this message translates to:
  /// **'{n}×'**
  String gapLegendTimes(int n);

  /// Gap legend's closing line.
  ///
  /// In en, this message translates to:
  /// **'Stacks never span a gap. Hover a marker for details.'**
  String get gapLegendNote;

  /// Gap legend button: switches the graph to the revset.
  ///
  /// In en, this message translates to:
  /// **'Show {revset}'**
  String gapLegendShow(String revset);

  /// View options row: the commit cards' width.
  ///
  /// In en, this message translates to:
  /// **'Card width'**
  String get graphCardWidth;

  /// Unit after the card width readout (pixels).
  ///
  /// In en, this message translates to:
  /// **'px'**
  String get graphCardWidthUnit;

  /// View options popover's last row: opens Settings on the General tab.
  ///
  /// In en, this message translates to:
  /// **'Appearance, diffs and more'**
  String get graphMoreSettings;

  /// VoiceOver name of the graph search field (a combobox).
  ///
  /// In en, this message translates to:
  /// **'Search the graph'**
  String get graphSearchLabel;

  /// VoiceOver name of the search field's pill and of its menu.
  ///
  /// In en, this message translates to:
  /// **'Search menu'**
  String get graphSearchMenu;

  /// VoiceOver name of the search field's suggestion list.
  ///
  /// In en, this message translates to:
  /// **'Suggestions'**
  String get graphSearchSuggestions;

  /// The graph search field's placeholder while it searches every scope.
  ///
  /// In en, this message translates to:
  /// **'Search changes, bookmarks, tags, authors, files…'**
  String get graphSearchPlaceholder;

  /// The graph search field's placeholder in a narrow window.
  ///
  /// In en, this message translates to:
  /// **'Search…'**
  String get graphSearchPlaceholderShort;

  /// A search scope's label (pill, menu rows, more rows).
  ///
  /// In en, this message translates to:
  /// **'{scope, select, change{Change} bookmark{Bookmark} tag{Tag} author{Author} file{File} description{Description} other{Any}}'**
  String graphSearchScope(String scope);

  /// A search scope in lower-case plural ("Recent changes", "Narrows the search to files").
  ///
  /// In en, this message translates to:
  /// **'{scope, select, change{changes} bookmark{bookmarks} tag{tags} author{authors} file{files} description{descriptions} other{results}}'**
  String graphSearchScopePlural(String scope);

  /// The heading of a suggestion group.
  ///
  /// In en, this message translates to:
  /// **'{scope, select, change{Changes} bookmark{Bookmarks} tag{Tags} author{Authors} file{Files} description{Descriptions} other{Results}}'**
  String graphSearchScopeGroup(String scope);

  /// The search field's placeholder in a scope.
  ///
  /// In en, this message translates to:
  /// **'{scope, select, change{Change ID, commit ID or description} bookmark{Bookmark name} tag{Tag name} author{Author name} file{Path, folder or glob} description{Text in descriptions} other{Search changes, bookmarks, tags, authors, files…}}'**
  String graphSearchScopePlaceholder(String scope);

  /// The search field's placeholder in a scope, in a narrow window.
  ///
  /// In en, this message translates to:
  /// **'{scope, select, change{Change or commit ID} bookmark{Bookmark name} tag{Tag name} author{Author name} file{Path or glob} description{Text} other{Search…}}'**
  String graphSearchScopePlaceholderShort(String scope);

  /// The menu's Change row: what it searches.
  ///
  /// In en, this message translates to:
  /// **'change ID · commit ID · description'**
  String get graphSearchChangeDetail;

  /// The menu's Bookmark row: what it searches.
  ///
  /// In en, this message translates to:
  /// **'name'**
  String get graphSearchBookmarkDetail;

  /// The menu's Tag row: what it searches.
  ///
  /// In en, this message translates to:
  /// **'name'**
  String get graphSearchTagDetail;

  /// Tag on a bookmark or tag suggestion whose remote ref no local ref tracks.
  ///
  /// In en, this message translates to:
  /// **'untracked'**
  String get graphSearchUntracked;

  /// Tooltip of the search field's ✕: it shows the default configuration again; name is jj's command (jj log).
  ///
  /// In en, this message translates to:
  /// **'Back to the default configuration — {name}'**
  String graphSearchBackToDefault(String name);

  /// The search field's ✕ while it only holds a draft, and Recent's Clear action.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get graphSearchClear;

  /// Tag on the menu row of the default search.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get graphSearchDefaultTag;

  /// The menu's jj log row while revsets.log is jj's builtin.
  ///
  /// In en, this message translates to:
  /// **'Your mutable changes plus trunk context'**
  String get graphSearchLogDetail;

  /// The menu's all() row.
  ///
  /// In en, this message translates to:
  /// **'Every visible commit, incl. immutable history'**
  String get graphSearchAllDetail;

  /// Menu heading over the scopes that select a change.
  ///
  /// In en, this message translates to:
  /// **'Go to'**
  String get graphSearchGoTo;

  /// The note beside the Go to heading.
  ///
  /// In en, this message translates to:
  /// **'selects a change · graph stays'**
  String get graphSearchGoToHint;

  /// Menu heading over the scopes that redraw the graph.
  ///
  /// In en, this message translates to:
  /// **'Filter by'**
  String get graphSearchFilterBy;

  /// The note beside the Filter by heading.
  ///
  /// In en, this message translates to:
  /// **'redraws the graph'**
  String get graphSearchFilterByHint;

  /// The menu's last row: opens the jj log Configurations window.
  ///
  /// In en, this message translates to:
  /// **'Edit Configurations…'**
  String get graphSearchEditConfigurations;

  /// The menu's jj log row while the effective revsets.log fails; message is jj's.
  ///
  /// In en, this message translates to:
  /// **'Fails: {message}'**
  String graphSearchBroken(String message);

  /// Heading of the recent searches in Any.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get graphSearchRecent;

  /// Heading of the recent searches in a scope; scope is graphSearchScopePlural.
  ///
  /// In en, this message translates to:
  /// **'Recent {scope}'**
  String graphSearchRecentIn(String scope);

  /// A suggestion row that narrows the search to one scope.
  ///
  /// In en, this message translates to:
  /// **'{count} more in {scope}'**
  String graphSearchMore(int count, String scope);

  /// Note over matches found in other scopes; scope is the picked search scope, named in the lower-case singular.
  ///
  /// In en, this message translates to:
  /// **'No {scope, select, change{change} bookmark{bookmark} tag{tag} author{author} file{file} description{description} other{any}} matches “{query}” — found elsewhere:'**
  String graphSearchFallback(String scope, String query);

  /// The suggestions' empty text in Any.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches “{query}”.'**
  String graphSearchNothing(String query);

  /// The suggestions' empty text in a single scope.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches “{query}” — in any scope.'**
  String graphSearchNothingAnywhere(String query);

  /// Tag on a suggestion whose change the graph does not show.
  ///
  /// In en, this message translates to:
  /// **'not in the graph'**
  String get graphSearchNotInView;

  /// Tag on the author row of the user (followed by jj's mine()).
  ///
  /// In en, this message translates to:
  /// **'you'**
  String get graphSearchYou;

  /// A suggestion row: filter by authors whose name contains the value (value is quoted).
  ///
  /// In en, this message translates to:
  /// **'Authors containing {value}'**
  String graphSearchAuthorsContaining(String value);

  /// A suggestion row: filter by descriptions containing the value (value is quoted).
  ///
  /// In en, this message translates to:
  /// **'Descriptions containing {value}'**
  String graphSearchDescriptionsContaining(String value);

  /// A typed value quoted in a message (curly quotes: messages only).
  ///
  /// In en, this message translates to:
  /// **'“{value}”'**
  String graphSearchQuoted(String value);

  /// A filter row's count; number is the formatted count.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 change} other{{number} changes}}'**
  String graphSearchCount(int count, String number);

  /// A filter row's count when it reached the cap.
  ///
  /// In en, this message translates to:
  /// **'{number}+ changes'**
  String graphSearchCountCapped(String number);

  /// Footer of a more row; scope is graphSearchScopePlural.
  ///
  /// In en, this message translates to:
  /// **'Narrows the search to {scope}'**
  String graphSearchNarrows(String scope);

  /// Footer of a go-to row whose change is shown.
  ///
  /// In en, this message translates to:
  /// **'Selects the change — the graph stays as it is'**
  String get graphSearchSelects;

  /// Footer of a go-to row whose change is not shown; all is jj's all().
  ///
  /// In en, this message translates to:
  /// **'Not in the graph — switches to {all} and selects it'**
  String graphSearchSwitches(String all);

  /// Footer key label: Enter shows (a scope, or a change beyond the view).
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get graphSearchKeyShow;

  /// Footer key label: Enter selects the change.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get graphSearchKeySelect;

  /// Footer key label: Enter filters the graph.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get graphSearchKeyFilter;

  /// Tooltip of the search pill while a scope is typed in; scope is graphSearchScope.
  ///
  /// In en, this message translates to:
  /// **'Search in: {scope}'**
  String graphSearchSearchIn(String scope);

  /// Tooltip of the search pill while a variant shows; name is jj's.
  ///
  /// In en, this message translates to:
  /// **'Showing {name}'**
  String graphSearchShowing(String name);

  /// Tooltip of the search pill at the default configuration; name is jj's command.
  ///
  /// In en, this message translates to:
  /// **'Default configuration: {name}'**
  String graphSearchDefault(String name);

  /// The top bar's primary button: runs jj new on the working copy.
  ///
  /// In en, this message translates to:
  /// **'New change'**
  String get newChange;

  /// Tooltip of the top bar's New change button, above the command jj new; @ is the working copy.
  ///
  /// In en, this message translates to:
  /// **'Starts an empty change on top of @.'**
  String get newChangeTooltip;

  /// VoiceOver name of the inspector panel showing the selected change.
  ///
  /// In en, this message translates to:
  /// **'Inspector'**
  String get inspectorLabel;

  /// VoiceOver name of the inspector's resize edge.
  ///
  /// In en, this message translates to:
  /// **'Inspector width'**
  String get inspectorWidth;

  /// The inspector's close button; Esc also closes it.
  ///
  /// In en, this message translates to:
  /// **'Close (Esc)'**
  String get inspectorClose;

  /// Tooltip over a change id or commit id in the inspector's header and in a change's peek; the full id shows below it.
  ///
  /// In en, this message translates to:
  /// **'Click to copy'**
  String get inspectorCopyId;

  /// Shown briefly under a change id or commit id in the inspector's header and in a change's peek after it was copied to the clipboard; announced to assistive tech too.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get inspectorIdCopied;

  /// Accessibility hint of a change id or commit id in the inspector's header and in a parent's peek: activating it copies the full id.
  ///
  /// In en, this message translates to:
  /// **'Copies the full ID'**
  String get inspectorCopyIdHint;

  /// Announced to assistive tech when the clipboard write failed and a popover shows the id as selectable text.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t copy. Select the ID to copy it.'**
  String get inspectorIdCopyFailed;

  /// Inspector header flag: the change is the working copy (@ is jj's symbol).
  ///
  /// In en, this message translates to:
  /// **'@ Working copy'**
  String get inspectorFlagWorkingCopy;

  /// Inspector header flag (and its tooltip): the change is immutable.
  ///
  /// In en, this message translates to:
  /// **'Immutable'**
  String get inspectorFlagImmutable;

  /// The Immutable flag's tooltip once the reason is known; the reason is jj's revset term, verbatim.
  ///
  /// In en, this message translates to:
  /// **'Immutable · {reason}'**
  String inspectorFlagImmutableReason(String reason);

  /// Inspector header flag: the change changes no files.
  ///
  /// In en, this message translates to:
  /// **'Empty'**
  String get inspectorFlagEmpty;

  /// Inspector header flag: the change has two or more parents.
  ///
  /// In en, this message translates to:
  /// **'Merge'**
  String get inspectorFlagMerge;

  /// Inspector header flag: the change has a conflict.
  ///
  /// In en, this message translates to:
  /// **'Conflict'**
  String get inspectorFlagConflict;

  /// The title of an undescribed mutable change; a click opens the describe form.
  ///
  /// In en, this message translates to:
  /// **'Describe this change…'**
  String get inspectorDescribePlaceholder;

  /// The title of an undescribed immutable change.
  ///
  /// In en, this message translates to:
  /// **'(no description set)'**
  String get inspectorNoDescription;

  /// VoiceOver hint of the inspector's title on a mutable change: activating it opens the describe form.
  ///
  /// In en, this message translates to:
  /// **'Describe'**
  String get inspectorDescribeHint;

  /// Describe form: the description's first line.
  ///
  /// In en, this message translates to:
  /// **'Subject'**
  String get inspectorSummary;

  /// Describe form: the rest of the description.
  ///
  /// In en, this message translates to:
  /// **'Details (optional)'**
  String get inspectorDetails;

  /// Describe form: closes the form, keeping the draft.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get inspectorCancel;

  /// Describe form: runs jj describe with the subject and details.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get inspectorSave;

  /// Inspector meta line: the word before the parents' short ids.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{parent} other{parents}}'**
  String inspectorParents(int count);

  /// Inspector meta line: the tooltip of a parent id that is no link — the parent is outside the graph's revset.
  ///
  /// In en, this message translates to:
  /// **'Parent {id} is not in the shown graph'**
  String inspectorParentAbsent(String id);

  /// VoiceOver: a parent id in the inspector's meta line, a link that selects the parent; subject is its first line ('no description' when empty).
  ///
  /// In en, this message translates to:
  /// **'Parent {id}, {subject}. Press to select it.'**
  String inspectorParentLink(String id, String subject);

  /// VoiceOver: a parent id link in the inspector's meta line while the parent's subject is not loaded yet.
  ///
  /// In en, this message translates to:
  /// **'Parent {id}. Press to select it.'**
  String inspectorParentLinkBare(String id);

  /// Parent id menu item: copies the parent's full change id.
  ///
  /// In en, this message translates to:
  /// **'Copy change ID'**
  String get inspectorParentCopy;

  /// Parent peek button and parent id menu item: selects the parent in the graph.
  ///
  /// In en, this message translates to:
  /// **'Select parent'**
  String get inspectorParentSelect;

  /// Parent peek distance line: the parent was committed less than a minute before the change.
  ///
  /// In en, this message translates to:
  /// **'less than a minute earlier'**
  String get parentDistanceUnderMinute;

  /// Parent peek distance line: the parent was committed this many minutes before the change (under an hour).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute earlier} other{{count} minutes earlier}}'**
  String parentDistanceMinutes(int count);

  /// Parent peek distance line: the parent was committed this many hours before the change, the same day.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour earlier} other{{count} hours earlier}}'**
  String parentDistanceHours(int count);

  /// Parent peek distance line: the parent was committed this many calendar days before the change.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day earlier} other{{count} days earlier}}'**
  String parentDistanceDays(int count);

  /// Parent peek distance line: how many cards the graph shows between the change and its parent; 'right below' for none.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{right below} =1{1 change between them in the graph} other{{count} changes between them in the graph}}'**
  String parentDistanceBetween(int count);

  /// Parent peek distance line: the time part, then the cards-between part.
  ///
  /// In en, this message translates to:
  /// **'{time} · {between}'**
  String parentDistance(String time, String between);

  /// Inspector action on an immutable change: jj new on it.
  ///
  /// In en, this message translates to:
  /// **'New change on top'**
  String get inspectorNewOnTop;

  /// Inspector action: jj edit, moving the working copy to the change.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get inspectorEdit;

  /// Inspector action: jj squash -r, folding the change into its parent.
  ///
  /// In en, this message translates to:
  /// **'Squash into parent'**
  String get inspectorSquash;

  /// Inspector split button: its label squashes the change into its parent; its chevron opens Squash into parent and Absorb into ancestors.
  ///
  /// In en, this message translates to:
  /// **'Squash'**
  String get inspectorSquashMenu;

  /// Inspector Squash split button's menu row: jj absorb --from, each hunk moved into the earlier change that last changed its lines.
  ///
  /// In en, this message translates to:
  /// **'Absorb into ancestors'**
  String get inspectorAbsorb;

  /// Why the inspector's Absorb into ancestors is disabled: jj would change nothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing to absorb: no part belongs to an earlier change.'**
  String get inspectorAbsorbNothing;

  /// The hint in the describe form and the composer under an edited draft: the change's description changed since the draft was started. Beside the Load new button.
  ///
  /// In en, this message translates to:
  /// **'The description changed since you opened this.'**
  String get inspectorDescriptionChanged;

  /// The button in the description-changed hint: puts the newest description into the fields and drops the edited draft.
  ///
  /// In en, this message translates to:
  /// **'Load new'**
  String get inspectorLoadNewDescription;

  /// The describe form in squash mode: runs jj squash with the combined description as edited.
  ///
  /// In en, this message translates to:
  /// **'Squash'**
  String get inspectorSquashConfirm;

  /// The Files header's checkbox: checks every file for the composer.
  ///
  /// In en, this message translates to:
  /// **'Pick all'**
  String get inspectorSelectAll;

  /// The Files header's checkbox while every file is checked: unchecks them all.
  ///
  /// In en, this message translates to:
  /// **'Unpick all'**
  String get inspectorDeselectAll;

  /// Composer on the working copy: runs jj commit with the checked files — the button while everything (or nothing) is picked, else the row under its chevron.
  ///
  /// In en, this message translates to:
  /// **'Commit'**
  String get inspectorCommit;

  /// Composer on the working copy while no file is picked: runs bare jj commit, which commits every file, including ones listed after the inspector opened.
  ///
  /// In en, this message translates to:
  /// **'Commit all'**
  String get inspectorCommitAll;

  /// Composer: runs jj split with the checked files — on another change always, on the working copy while only a part is picked.
  ///
  /// In en, this message translates to:
  /// **'Split'**
  String get inspectorSplit;

  /// Composer result preview: tooltip of a bookmark chip on the part where the run leaves the bookmark.
  ///
  /// In en, this message translates to:
  /// **'{name} lands here'**
  String inspectorComposerBookmarkHere(String name);

  /// Composer menu line: two bookmark names joined.
  ///
  /// In en, this message translates to:
  /// **'{first} and {second}'**
  String inspectorComposerBookmarkPair(String first, String second);

  /// Composer menu line: three or more bookmarks, counted.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} bookmarks}}'**
  String inspectorComposerBookmarkCount(int count);

  /// Composer split button's menu: the quiet line under the row whose verb (jj split) moves the change's bookmarks to the rest. names is one name, two joined by and, or a count of bookmarks.
  ///
  /// In en, this message translates to:
  /// **'{names} {count, plural, =1{moves} other{move}} to the new working copy'**
  String inspectorComposerBookmarksMove(String names, int count);

  /// Composer split button's menu: the quiet line under the row whose verb leaves the change's bookmarks on the change, which keeps the picked part. names is one name, two joined by and, or a count of bookmarks.
  ///
  /// In en, this message translates to:
  /// **'{names} {count, plural, =1{stays} other{stay}} on this change, with what you picked'**
  String inspectorComposerBookmarksStay(String names, int count);

  /// Composer on another change: the only text beside Cancel while every file is picked (no fields, no Split button).
  ///
  /// In en, this message translates to:
  /// **'Everything is picked — Split needs something left behind. To describe this change, click its description.'**
  String get inspectorSplitAllHint;

  /// Composer on the working copy: the placeholder of the new commit's first line.
  ///
  /// In en, this message translates to:
  /// **'Subject: what you did'**
  String get inspectorComposerSummaryAt;

  /// Composer on another change: the placeholder of the selected part's first line.
  ///
  /// In en, this message translates to:
  /// **'Subject: what the picked parts do'**
  String get inspectorComposerSummarySplit;

  /// Composer result preview on the working copy: the new @ that keeps the unchecked files.
  ///
  /// In en, this message translates to:
  /// **'New working copy'**
  String get inspectorComposerNewWorkingCopy;

  /// Composer result preview: what the new working copy is for.
  ///
  /// In en, this message translates to:
  /// **'stays here to keep working'**
  String get inspectorComposerStays;

  /// Composer result preview on another change: the part that keeps the unchecked files.
  ///
  /// In en, this message translates to:
  /// **'Rest'**
  String get inspectorComposerRest;

  /// Composer result preview: the rest keeps the change's description.
  ///
  /// In en, this message translates to:
  /// **'keeps “{subject}”'**
  String inspectorComposerKeeps(String subject);

  /// Composer result preview: the part with the checked files.
  ///
  /// In en, this message translates to:
  /// **'Picked'**
  String get inspectorComposerSelected;

  /// inspectorComposerSelected on the working copy while nothing is picked: every file goes into the commit.
  ///
  /// In en, this message translates to:
  /// **'Everything'**
  String get inspectorComposerEverything;

  /// Composer result preview: a part without files.
  ///
  /// In en, this message translates to:
  /// **'empty'**
  String get inspectorComposerEmpty;

  /// Composer result preview: the subject field is empty.
  ///
  /// In en, this message translates to:
  /// **'no description yet'**
  String get inspectorComposerNoDescription;

  /// Composer result preview: the selected part's summary, quoted.
  ///
  /// In en, this message translates to:
  /// **'“{summary}”'**
  String inspectorComposerMessage(String summary);

  /// Composer button: jj restore of the picked files or parts, which sets them back to the parent's content. Never "Revert" (jj revert is another verb).
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get inspectorDiscard;

  /// Title of the question before the project is closed, switched or quit while the inspector keeps typed descriptions that were not saved.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Discard your unsaved description?} other{Discard {count} unsaved descriptions?}}'**
  String inspectorDraftsDiscardTitle(int count);

  /// Body of the question about unsaved descriptions: where the text is, and what Cancel does.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{You typed it in the inspector and haven’t saved it. Cancel keeps it here.} other{You typed them in the inspector and haven’t saved them. Cancel keeps them here.}}'**
  String inspectorDraftsDiscardBody(int count);

  /// Button of the question about unsaved descriptions: lets the project go without them.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Discard description} other{Discard descriptions}}'**
  String inspectorDraftsDiscardConfirm(int count);

  /// Composer result preview on @ while the pointer is on Discard: the working copy keeps the files that are not discarded.
  ///
  /// In en, this message translates to:
  /// **'Keeps'**
  String get inspectorComposerKeepsAt;

  /// Composer result preview on another change while the pointer is on Discard: the change keeps the files that are not discarded.
  ///
  /// In en, this message translates to:
  /// **'This change keeps'**
  String get inspectorComposerThisKeeps;

  /// Composer result preview while the pointer is on Discard: the picked files or parts it throws away.
  ///
  /// In en, this message translates to:
  /// **'Discarded'**
  String get inspectorComposerDiscarded;

  /// Composer result preview while the pointer is on Discard: the change keeps its description, and its descendants stay.
  ///
  /// In en, this message translates to:
  /// **'description and descendants stay'**
  String get inspectorComposerDiscardStays;

  /// Composer result preview while the pointer is on Discard: what jj restore does to the picked files or parts.
  ///
  /// In en, this message translates to:
  /// **'set back to the parent’s content'**
  String get inspectorComposerDiscardBack;

  /// Inspector action: jj abandon, with no confirmation.
  ///
  /// In en, this message translates to:
  /// **'Abandon'**
  String get inspectorAbandon;

  /// Why the inspector's actions are disabled while another jj action runs.
  ///
  /// In en, this message translates to:
  /// **'Another action is running'**
  String get inspectorBusy;

  /// Heading of the inspector's file list.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get inspectorChanges;

  /// VoiceOver label of the inspector's file list and diff while the change's files load.
  ///
  /// In en, this message translates to:
  /// **'Loading files'**
  String get inspectorLoadingChanges;

  /// The number of files in a row of the composer. VoiceOver also reads it for the number beside the Files heading.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file} other{{count} files}}'**
  String inspectorFileCount(int count);

  /// The quiet word after the name of a file the change adds.
  ///
  /// In en, this message translates to:
  /// **'new'**
  String get inspectorFileNew;

  /// The quiet word after the name of a file the change removes.
  ///
  /// In en, this message translates to:
  /// **'deleted'**
  String get inspectorFileDeleted;

  /// The quiet word after the name of a renamed or copied file: the old file name, or the old path when the folder changed.
  ///
  /// In en, this message translates to:
  /// **'from {old}'**
  String inspectorFileFrom(String old);

  /// File list of an empty working copy.
  ///
  /// In en, this message translates to:
  /// **'No file changes yet — whatever you edit in your editor lands here.'**
  String get inspectorEmptyWorkingCopy;

  /// File list of a merge that changes nothing itself.
  ///
  /// In en, this message translates to:
  /// **'A merge — no file changes of its own.'**
  String get inspectorEmptyMerge;

  /// File list of the root commit.
  ///
  /// In en, this message translates to:
  /// **'The root of all history.'**
  String get inspectorEmptyRoot;

  /// File list of any other empty change.
  ///
  /// In en, this message translates to:
  /// **'This change has no file changes.'**
  String get inspectorEmpty;

  /// Bookmark chip state: a local bookmark without a tracked remote.
  ///
  /// In en, this message translates to:
  /// **'local'**
  String get inspectorBookmarkLocal;

  /// Bookmark chip state: a remote-tracking bookmark.
  ///
  /// In en, this message translates to:
  /// **'remote'**
  String get inspectorBookmarkRemote;

  /// Bookmark chip state: the bookmark's target is a conflict (jj's `??`).
  ///
  /// In en, this message translates to:
  /// **'conflicted'**
  String get inspectorBookmarkConflicted;

  /// A verb's refusal: its revision no longer resolves (jj CLI's wording).
  ///
  /// In en, this message translates to:
  /// **'Revision `{id}` doesn\'t exist'**
  String toastRevisionNotFound(String id);

  /// Files header: how many of the listed files are marked Viewed.
  ///
  /// In en, this message translates to:
  /// **'{viewed}/{total} viewed'**
  String inspectorViewedCount(int viewed, int total);

  /// Tooltip of the Files header's viewed counter.
  ///
  /// In en, this message translates to:
  /// **'{viewed} of {total} files viewed'**
  String inspectorViewedCountTooltip(int viewed, int total);

  /// Files header when every listed file is marked Viewed (after a check mark).
  ///
  /// In en, this message translates to:
  /// **'all viewed'**
  String get inspectorAllViewed;

  /// Files header button: mark every listed file Viewed.
  ///
  /// In en, this message translates to:
  /// **'Mark all'**
  String get inspectorMarkAllViewed;

  /// Files header button: clear every listed file's Viewed mark.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get inspectorResetViewed;

  /// The diff block's review toggle.
  ///
  /// In en, this message translates to:
  /// **'Viewed'**
  String get inspectorViewed;

  /// Added to the accessible name of a file row or folder row that holds a conflicted file.
  ///
  /// In en, this message translates to:
  /// **'Conflict'**
  String get inspectorConflict;

  /// Tooltip of a conflicted file row. The path is the row's usual tooltip: its path, or `old → new` for a rename or copy.
  ///
  /// In en, this message translates to:
  /// **'{path} · conflict'**
  String inspectorFileConflictTooltip(String path);

  /// Tooltip of a folder row in the tree file list when a file below it is conflicted.
  ///
  /// In en, this message translates to:
  /// **'{path} · holds a conflict'**
  String inspectorFolderConflictTooltip(String path);

  /// Tooltip of the Viewed toggle while the file is not viewed.
  ///
  /// In en, this message translates to:
  /// **'Mark as viewed'**
  String get inspectorMarkViewed;

  /// Tooltip of the Viewed toggle while the file is viewed.
  ///
  /// In en, this message translates to:
  /// **'Mark as not viewed'**
  String get inspectorMarkNotViewed;

  /// The folded diff of a viewed file; a click unfolds it and clears Viewed.
  ///
  /// In en, this message translates to:
  /// **'Viewed — diff collapsed. Click to expand it.'**
  String get inspectorViewedFolded;

  /// Accessible name of the Files header's flat / tree switch.
  ///
  /// In en, this message translates to:
  /// **'File list'**
  String get inspectorFileList;

  /// Story 10.39: tooltip of the file list switch's flat segment.
  ///
  /// In en, this message translates to:
  /// **'Flat list'**
  String get inspectorFileListFlat;

  /// Story 10.39: tooltip of the file list switch's tree segment.
  ///
  /// In en, this message translates to:
  /// **'Tree'**
  String get inspectorFileListTree;

  /// Tooltip of the file list's funnel button while no file mask is ticked.
  ///
  /// In en, this message translates to:
  /// **'Hide files by name'**
  String get fileMasksButtonTooltip;

  /// Tooltip of the file list's funnel button while file masks are ticked.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Hiding files matching 1 mask} other{Hiding files matching {count} masks}}'**
  String fileMasksButtonActiveTooltip(int count);

  /// Accessible name of the file masks popover.
  ///
  /// In en, this message translates to:
  /// **'Hide files'**
  String get fileMasksPopoverLabel;

  /// The file masks popover's heading.
  ///
  /// In en, this message translates to:
  /// **'Hide files matching'**
  String get fileMasksTitle;

  /// Placeholder of the file masks popover's field; ↵ adds the mask.
  ///
  /// In en, this message translates to:
  /// **'Add a mask, e.g. *.g.dart  ↵'**
  String get fileMasksPlaceholder;

  /// Accessible name of the file masks popover's field.
  ///
  /// In en, this message translates to:
  /// **'New file mask'**
  String get fileMasksFieldLabel;

  /// Accessible name of a ticked file mask's checkbox.
  ///
  /// In en, this message translates to:
  /// **'Stop hiding {mask}'**
  String fileMasksStopHiding(String mask);

  /// Accessible name of an unticked file mask's checkbox.
  ///
  /// In en, this message translates to:
  /// **'Hide {mask}'**
  String fileMasksHideMask(String mask);

  /// Accessible name of a file mask's remove button.
  ///
  /// In en, this message translates to:
  /// **'Remove {mask}'**
  String fileMasksRemove(String mask);

  /// Tooltip of a file mask's remove button.
  ///
  /// In en, this message translates to:
  /// **'Remove from the list'**
  String get fileMasksRemoveTooltip;

  /// The file masks popover's footer: the mask syntax.
  ///
  /// In en, this message translates to:
  /// **'* and ? match inside a name, ** across folders. A mask with “/” matches the path. Separate several with commas.'**
  String get fileMasksFooter;

  /// The hint row below the file list while ticked masks hide files. showing is true while the hidden files are listed anyway, else false; picked is how many hidden files are picked (all, some or none), or off when the change takes no picks.
  ///
  /// In en, this message translates to:
  /// **'{showing, select, true{{count, plural, =1{1 file matches your masks} other{{count} files match your masks}}} other{{count, plural, =1{1 file hidden} other{{count} files hidden}}}}{picked, select, all{ · all picked} some{ · some picked} none{ · none picked} other{}}'**
  String fileMasksHint(int count, String showing, String picked);

  /// Accessible name of the hint row's checkbox; it picks or unpicks every hidden file.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Pick the hidden file} other{Pick the {count} hidden files}}'**
  String fileMasksPickHidden(int count);

  /// Hint row button: list the hidden files again, dimmed, for this change.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get fileMasksShow;

  /// Hint row button while the hidden files are shown: hide them again.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get fileMasksHideShown;

  /// Hint row button: opens the file masks popover.
  ///
  /// In en, this message translates to:
  /// **'Masks…'**
  String get fileMasksMasks;

  /// Tooltip of a file row a ticked mask hides, while the hidden files are shown. The path is the row's usual tooltip: its path, or `old → new` for a rename or copy.
  ///
  /// In en, this message translates to:
  /// **'{path} · hidden by a file mask'**
  String fileMasksMaskedTooltip(String path);

  /// Added to the accessible name of a file row a ticked mask hides.
  ///
  /// In en, this message translates to:
  /// **'hidden by a file mask'**
  String get fileMasksMaskedLabel;

  /// Story 10.39: tooltip of the diff header's path; a click copies the absolute path.
  ///
  /// In en, this message translates to:
  /// **'Click to copy {path}'**
  String inspectorCopyPath(String path);

  /// Story 10.39: accessibility hint of the diff header's path button.
  ///
  /// In en, this message translates to:
  /// **'Copies the absolute path'**
  String get inspectorCopyPathHint;

  /// The bookmark or tag chip's context menu row: copies the name as one shell word that a jj command reads.
  ///
  /// In en, this message translates to:
  /// **'Copy name'**
  String get inspectorCopyName;

  /// Story 10.39: the Open row of a file or line menu while no editor is chosen; opens Settings › General.
  ///
  /// In en, this message translates to:
  /// **'Choose editor…'**
  String get filesChooseEditor;

  /// Story 10.39: the right column of the Choose editor… row: where the editor is chosen.
  ///
  /// In en, this message translates to:
  /// **'Settings › General › Editor'**
  String get filesChooseEditorHint;

  /// Story 10.39: the Open row of a file's context menu; editor is a product name or 'Editor'.
  ///
  /// In en, this message translates to:
  /// **'Open in {editor}'**
  String filesOpenIn(String editor);

  /// Story 10.39: the Open row of a diff line's context menu.
  ///
  /// In en, this message translates to:
  /// **'Open in {editor} at line {line}'**
  String filesOpenInAtLine(String editor, int line);

  /// Story 10.40: note under the Open row of a diff line's menu when the file on disk has fewer lines than that line, so the editor opens the file at its start.
  ///
  /// In en, this message translates to:
  /// **'Line {line} is not in the file on disk — opens at its start'**
  String filesLinePastEnd(int line);

  /// Story 10.39: the name in 'Open in Editor' when the editor is a custom command.
  ///
  /// In en, this message translates to:
  /// **'Editor'**
  String get filesEditorCustom;

  /// Story 10.39: context menu row of a file or folder; shows it selected in Finder.
  ///
  /// In en, this message translates to:
  /// **'Reveal in Finder'**
  String get filesReveal;

  /// Story 10.39: context menu row; copies the absolute path.
  ///
  /// In en, this message translates to:
  /// **'Copy path'**
  String get filesCopyPath;

  /// Story 10.39: context menu row; copies the path inside the repository.
  ///
  /// In en, this message translates to:
  /// **'Copy relative path'**
  String get filesCopyRelativePath;

  /// Context menu row of a file or folder in the working copy's file list; opens the dialog that adds a rule to an ignore file.
  ///
  /// In en, this message translates to:
  /// **'Ignore…'**
  String get filesIgnore;

  /// Story 10.39: a diff line's context menu row; copies the absolute path, a colon and the line number.
  ///
  /// In en, this message translates to:
  /// **'Copy path:line'**
  String get filesCopyPathLine;

  /// Story 10.39: note ending a file's or line's menu on a change other than the working copy (@ is jj's symbol).
  ///
  /// In en, this message translates to:
  /// **'Opens the file on disk — @’s version; a later change may have moved its lines.'**
  String get filesOnDiskNote;

  /// Story 10.39: why Open and Reveal are disabled: the path does not exist on disk.
  ///
  /// In en, this message translates to:
  /// **'{path} is not in the working copy.'**
  String filesNotOnDisk(String path);

  /// Story 10.39: error toast when an editor or Finder could not be started.
  ///
  /// In en, this message translates to:
  /// **'Could not start {program}: {reason}'**
  String filesStartFailed(String program, String reason);

  /// Story 10.39: the reason in 'Could not start …' when the program is not on PATH.
  ///
  /// In en, this message translates to:
  /// **'not found on the login shell’s PATH'**
  String get filesStartNotFound;

  /// Accessible name of the diff's layout toggle.
  ///
  /// In en, this message translates to:
  /// **'Diff layout'**
  String get inspectorDiffLayout;

  /// Diff layout: one column.
  ///
  /// In en, this message translates to:
  /// **'Unified'**
  String get inspectorDiffUnified;

  /// Diff layout: the left side beside the right.
  ///
  /// In en, this message translates to:
  /// **'Side by side'**
  String get inspectorDiffSideBySide;

  /// The diff of a binary file, which has no lines.
  ///
  /// In en, this message translates to:
  /// **'Binary file'**
  String get inspectorDiffBinary;

  /// The diff of a file whose only change is its executable bit.
  ///
  /// In en, this message translates to:
  /// **'Executable bit changed'**
  String get inspectorDiffModeChange;

  /// VoiceOver name and tooltip of an unchecked part checkbox in a hunk: Commit / Split takes this part's lines. The 1-based line range on the new side (the old side for a pure deletion).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Pick line {start}} other{Pick lines {start}–{end}}}'**
  String inspectorPartPick(int count, int start, int end);

  /// VoiceOver name and tooltip of a checked part checkbox in a hunk: Commit / Split leaves this part's lines. The 1-based line range on the new side (the old side for a pure deletion).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Unpick line {start}} other{Unpick lines {start}–{end}}}'**
  String inspectorPartUnpick(int count, int start, int end);

  /// Under a change's description cut to three lines in the inspector: shows the whole description.
  ///
  /// In en, this message translates to:
  /// **'Show more'**
  String get inspectorShowMore;

  /// Under a change's opened description in the inspector: cuts it back to three lines.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get inspectorShowLess;

  /// VoiceOver name of the divider between the inspector's file list and its diff: an adjustable value, the file list's share.
  ///
  /// In en, this message translates to:
  /// **'Files and diff'**
  String get inspectorSplitLabel;

  /// Tooltip of the divider between the inspector's file list and its diff.
  ///
  /// In en, this message translates to:
  /// **'Drag to resize · double-click to reset'**
  String get inspectorSplitTooltip;

  /// VoiceOver name and tooltip of the mode-change row's checkbox: whether Commit / Split takes the file's new executable bit.
  ///
  /// In en, this message translates to:
  /// **'Pick the executable bit'**
  String get inspectorModeCheck;

  /// The diff of a file with no hunks otherwise (a pure rename, an empty file).
  ///
  /// In en, this message translates to:
  /// **'No line changes'**
  String get inspectorDiffNoLines;

  /// The diff of a file whose changes all read as unchanged while the diff ignores whitespace (the diff options menu).
  ///
  /// In en, this message translates to:
  /// **'Only whitespace changed in this file.'**
  String get inspectorDiffOnlyWhitespace;

  /// VoiceOver name and tooltip of the diff options menu button, the last control of the diff header: the whitespace choice's label and jj's diff.color-words.context.
  ///
  /// In en, this message translates to:
  /// **'Diff options — {whitespace}, {count, plural, =1{1 context line} other{{count} context lines}}'**
  String inspectorDiffOptions(String whitespace, int count);

  /// VoiceOver name and tooltip of the diff options menu button while jj cannot read diff.color-words.context.
  ///
  /// In en, this message translates to:
  /// **'Diff options — {whitespace}, context lines unreadable'**
  String inspectorDiffOptionsUnreadable(String whitespace);

  /// Heading of the whitespace choices in the diff options menu.
  ///
  /// In en, this message translates to:
  /// **'Whitespace'**
  String get diffWhitespaceHead;

  /// Whitespace choice (diff options menu, Settings › Diffs): every whitespace change shows, as jj diff.
  ///
  /// In en, this message translates to:
  /// **'Show all whitespace'**
  String get diffWhitespaceShowAll;

  /// Whitespace choice (diff options menu, Settings › Diffs): changes in the amount of whitespace read as unchanged, as jj diff -b.
  ///
  /// In en, this message translates to:
  /// **'Ignore changes in amount'**
  String get diffWhitespaceIgnoreAmount;

  /// Whitespace choice (diff options menu, Settings › Diffs): all whitespace is ignored, as jj diff -w.
  ///
  /// In en, this message translates to:
  /// **'Ignore all whitespace'**
  String get diffWhitespaceIgnoreAll;

  /// Heading of the context-line choices in the diff options menu (jj's diff.color-words.context).
  ///
  /// In en, this message translates to:
  /// **'Context lines'**
  String get diffContextHead;

  /// Heading of the diff options menu's side-by-side choices; shown only in that layout.
  ///
  /// In en, this message translates to:
  /// **'Side by side'**
  String get diffSideBySideHead;

  /// Diff options menu item, checked while one horizontal scroll moves both sides of a side-by-side diff.
  ///
  /// In en, this message translates to:
  /// **'Scroll sides together'**
  String get diffScrollTogether;

  /// Hint beside the context-line choice 3 in the diff options menu.
  ///
  /// In en, this message translates to:
  /// **'jj’s default'**
  String get diffContextDefault;

  /// Story 10.40: note under the context-line choices of the diff options menu when the repo or workspace config sets diff.color-words.context, so a pick (written to the user config) may not change the diff.
  ///
  /// In en, this message translates to:
  /// **'Set in this repository’s config, which wins'**
  String get diffContextFromRepo;

  /// The note at the end of the diff options menu.
  ///
  /// In en, this message translates to:
  /// **'Every diff follows these. Choosing Context lines writes jj’s diff.color-words.context to your user config, as Settings › General › Diffs does. A picked part shows its hidden whitespace lines, so a commit holds nothing you didn’t see.'**
  String get diffOptionsNote;

  /// Story 10.41: the row that stands for lines jj diff -w / -b skips because they changed only in whitespace, while they are hidden; its Show button reveals them below it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 more line with only whitespace changes} other{{count} more lines with only whitespace changes}}'**
  String inspectorGapClosed(int count);

  /// Story 10.41: the same row while its lines show below it; its Hide button hides them again (no button while a pick keeps them shown).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 line with only whitespace changes} other{{count} lines with only whitespace changes}}'**
  String inspectorGapOpen(int count);

  /// Story 10.43: the quiet row that stands for unchanged lines the diff does not show (before, between or after its hunks); its controls open them.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 unchanged line} other{{count} unchanged lines}}'**
  String inspectorUnchangedLines(int count);

  /// Story 10.43: VoiceOver name and tooltip of the ↕ button on a row of at most 20 unchanged lines: it shows them all.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Show 1 line} other{Show {count} lines}}'**
  String inspectorUnchangedShow(int count);

  /// Story 10.43: VoiceOver name and tooltip of the ↓ button on a row of unchanged lines: it shows the first lines of the run, below the lines above it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Show 1 line below} other{Show {count} lines below}}'**
  String inspectorUnchangedShowBelow(int count);

  /// Story 10.43: VoiceOver name and tooltip of the ↑ button on a row of unchanged lines: it shows the last lines of the run, above the lines below it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Show 1 line above} other{Show {count} lines above}}'**
  String inspectorUnchangedShowAbove(int count);

  /// Story 10.43: the button on a row of more than 20 unchanged lines that shows all of them.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get inspectorUnchangedShowAll;

  /// Story 10.41: the button on a whitespace gap row that shows its hidden lines.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get inspectorGapShow;

  /// Story 10.41: VoiceOver name of the gap row's Show button, with the number of lines it shows.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Show 1 line with only whitespace changes} other{Show {count} lines with only whitespace changes}}'**
  String inspectorGapShowLabel(int count);

  /// Story 10.41: VoiceOver name of the gap row's Hide button, with the number of lines it hides.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Hide 1 line with only whitespace changes} other{Hide {count} lines with only whitespace changes}}'**
  String inspectorGapHideLabel(int count);

  /// Story 10.41: the button on an open whitespace gap row that hides its lines again.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get inspectorGapHide;

  /// Story 10.41: tooltip of the gap row's Hide button.
  ///
  /// In en, this message translates to:
  /// **'Hide these lines again'**
  String get inspectorGapHideTooltip;

  /// The row a part made only of whitespace changes folds into while the diff ignores whitespace; its Show button shows its lines.
  ///
  /// In en, this message translates to:
  /// **'⋯ {count, plural, =1{1 line} other{{count} lines}} changed whitespace only'**
  String inspectorFoldText(int count);

  /// Tooltip of the Show button on a folded whitespace-only row and on a whitespace gap row.
  ///
  /// In en, this message translates to:
  /// **'Show these lines'**
  String get inspectorFoldShowTooltip;

  /// VoiceOver name and tooltip of an unchecked folded row's checkbox: Commit / Split takes the part's lines, and the row opens.
  ///
  /// In en, this message translates to:
  /// **'Pick these whitespace-only lines'**
  String get inspectorFoldPick;

  /// Story 10.41: VoiceOver name and tooltip of a picked whitespace-only part's checkbox on its open row: Commit / Split no longer takes the part's lines.
  ///
  /// In en, this message translates to:
  /// **'Unpick these whitespace-only lines'**
  String get inspectorFoldUnpick;

  /// Operation toast after jj abandon; changes is a list of change ids.
  ///
  /// In en, this message translates to:
  /// **'Abandoned {changes}'**
  String toastAbandoned(String changes);

  /// Operation toast after jj revert: change was reverted, the new change inverse holds its inverse.
  ///
  /// In en, this message translates to:
  /// **'Reverted {change} — {inverse} undoes it'**
  String toastReverted(String change, String inverse);

  /// Operation toast after jj revert when jj reported no new change.
  ///
  /// In en, this message translates to:
  /// **'Reverted {change}'**
  String toastRevertedAlone(String change);

  /// Operation toast after jj squash -r when the change's parent is not shown in the graph; source is a change id.
  ///
  /// In en, this message translates to:
  /// **'Squashed {source} into its parent'**
  String toastSquashedIntoParent(String source);

  /// Operation toast after jj squash; both are change ids.
  ///
  /// In en, this message translates to:
  /// **'Squashed {source} into {destination}'**
  String toastSquashed(String source, String destination);

  /// Operation toast after jj absorb; source is the change id the hunks came from, count the number of changes they went into.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Absorbed {source} into 1 change} other{Absorbed {source} into {count} changes}}'**
  String toastAbsorbed(int count, String source);

  /// Operation toast after jj commit: change is the committed change id, subject its first line.
  ///
  /// In en, this message translates to:
  /// **'Committed {change} · “{subject}”'**
  String toastCommitted(String change, String subject);

  /// Operation toast after jj commit without a description.
  ///
  /// In en, this message translates to:
  /// **'Committed {change}'**
  String toastCommittedAlone(String change);

  /// Operation toast after jj split: change kept the selected files, the new change rest holds the others.
  ///
  /// In en, this message translates to:
  /// **'Split {change} — the rest is now {rest}'**
  String toastSplit(String change, String rest);

  /// Operation toast after jj split when jj reported no new change.
  ///
  /// In en, this message translates to:
  /// **'Split {change}'**
  String toastSplitAlone(String change);

  /// Operation toast after jj bookmark create; names are bookmark names, target a change id.
  ///
  /// In en, this message translates to:
  /// **'Created {names} on {target}'**
  String toastBookmarkCreated(String names, String target);

  /// Operation toast after jj bookmark delete; names are bookmark names.
  ///
  /// In en, this message translates to:
  /// **'Deleted {names}'**
  String toastBookmarkDeleted(String names);

  /// Operation toast after jj bookmark move; names are bookmark names, target a change id.
  ///
  /// In en, this message translates to:
  /// **'Moved {names} to {target}'**
  String toastBookmarkMoved(String names, String target);

  /// Operation toast after a drop ran jj rebase -s/-r … -o; both are change ids.
  ///
  /// In en, this message translates to:
  /// **'Moved {source} onto {target}'**
  String toastRebasedOnto(String source, String target);

  /// Operation toast after a drop ran jj rebase -r … -A; both are change ids.
  ///
  /// In en, this message translates to:
  /// **'Inserted {source} after {target}'**
  String toastRebasedAfter(String source, String target);

  /// Operation toast after a drop ran jj rebase -r … -B; both are change ids.
  ///
  /// In en, this message translates to:
  /// **'Inserted {source} before {target}'**
  String toastRebasedBefore(String source, String target);

  /// Operation toast after jj new with two or more parents (a drop's New merge change); both are change ids.
  ///
  /// In en, this message translates to:
  /// **'Merged {first} and {second} in a new change'**
  String toastMerged(String first, String second);

  /// Operation toast after a drop ran jj duplicate … -o; both are change ids.
  ///
  /// In en, this message translates to:
  /// **'Duplicated {source} onto {target}'**
  String toastDuplicated(String source, String target);

  /// Drop menu row: jj rebase -s (the dragged change and its descendants onto the target).
  ///
  /// In en, this message translates to:
  /// **'Move here'**
  String get dropMoveHere;

  /// Drop menu row: jj rebase -r (only the dragged change onto the target).
  ///
  /// In en, this message translates to:
  /// **'Move only this change'**
  String get dropMoveOnly;

  /// Drop menu row: jj rebase -r … -A (insert the dragged change after the target).
  ///
  /// In en, this message translates to:
  /// **'Insert after'**
  String get dropInsertAfter;

  /// Drop menu row: jj rebase -r … -B (insert the dragged change before the target).
  ///
  /// In en, this message translates to:
  /// **'Insert before'**
  String get dropInsertBefore;

  /// Drop menu row: jj squash --from … --into the target.
  ///
  /// In en, this message translates to:
  /// **'Squash into this change'**
  String get dropSquash;

  /// Drop menu row: jj new with the target and the dragged change as parents.
  ///
  /// In en, this message translates to:
  /// **'New merge change'**
  String get dropNewMerge;

  /// Drop menu row: jj duplicate … -o the target.
  ///
  /// In en, this message translates to:
  /// **'Duplicate here'**
  String get dropDuplicate;

  /// Drop menu row: jj bookmark move of the dragged bookmark to the target.
  ///
  /// In en, this message translates to:
  /// **'Move {name} here'**
  String dropMoveBookmark(String name);

  /// Drop menu row for dragged files or hunks: jj squash --from … --into the target (Story 10.27).
  ///
  /// In en, this message translates to:
  /// **'Move into this change'**
  String get dropMoveInto;

  /// Drop menu row for dragged files or hunks: jj split -r … -A the target, the selection becomes a new change after it (Story 10.27).
  ///
  /// In en, this message translates to:
  /// **'Into a new change after'**
  String get dropNewAfter;

  /// Drop menu row for dragged files or hunks: jj split -r … -B the target, the selection becomes a new change before it (Story 10.27).
  ///
  /// In en, this message translates to:
  /// **'Into a new change before'**
  String get dropNewBefore;

  /// Under the drag ghost of dragged files or hunks while no change that takes them is under the pointer (Story 10.27).
  ///
  /// In en, this message translates to:
  /// **'Drop on the change it belongs to'**
  String get dragHintDiff;

  /// Label of dragged whole files when there are several (Story 10.27).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file} other{{count} files}}'**
  String dragDiffFiles(int count);

  /// Label of dragged parts of one file; name is the file's name.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{a part of {name}} other{{count} parts of {name}}}'**
  String dragDiffHunksOf(int count, String name);

  /// Label of dragged parts of several files.
  ///
  /// In en, this message translates to:
  /// **'{count} parts from {files} files'**
  String dragDiffHunksFrom(int count, int files);

  /// Operation toast after dragged files or hunks ran jj squash --from … --into (Story 10.27); what is the drag's label, target a change id.
  ///
  /// In en, this message translates to:
  /// **'Moved {what} into {target}'**
  String toastMovedInto(String what, String target);

  /// Operation toast after dragged files or hunks ran jj split -r … -A (Story 10.27); what is the drag's label, target a change id.
  ///
  /// In en, this message translates to:
  /// **'Moved {what} into a new change after {target}'**
  String toastMovedNewAfter(String what, String target);

  /// Operation toast after dragged files or hunks ran jj split -r … -B (Story 10.27); what is the drag's label, target a change id.
  ///
  /// In en, this message translates to:
  /// **'Moved {what} into a new change before {target}'**
  String toastMovedNewBefore(String what, String target);

  /// Operation toast after the composer's Discard ran jj restore (Story 10.53); what is the picked files' or hunks' label, target @ or a change id.
  ///
  /// In en, this message translates to:
  /// **'Discarded {what} from {target}'**
  String toastDiscarded(String what, String target);

  /// Warning before a bookmark move that is not a fast-forward (jj moves it and warns), when no change left behind is on a remote bookmark that this one tracks: under the drag ghost's command, below the field of Move to… and below the list of the move picker. VoiceOver hears it too.
  ///
  /// In en, this message translates to:
  /// **'The bookmark leaves commits behind.'**
  String get dragBackwardsWarning;

  /// dragBackwardsWarning, in the same three places, when a change left behind is also on a remote bookmark that this one tracks.
  ///
  /// In en, this message translates to:
  /// **'The bookmark leaves commits behind. A push takes them off the remote’s bookmark too.'**
  String get dragBackwardsWarningRemote;

  /// VoiceOver label of the drop menu that opens over a change while something is dragged onto it.
  ///
  /// In en, this message translates to:
  /// **'Drop actions'**
  String get dropMenuLabel;

  /// Under the drag ghost of a change while no change that takes it is under the pointer.
  ///
  /// In en, this message translates to:
  /// **'Drop on a change'**
  String get dragHintChange;

  /// Under the drag ghost of a bookmark while no change that takes it is under the pointer.
  ///
  /// In en, this message translates to:
  /// **'Drop on the change it should point to'**
  String get dragHintBookmark;

  /// Operation toast after jj bookmark rename.
  ///
  /// In en, this message translates to:
  /// **'Renamed {oldName} to {newName}'**
  String toastBookmarkRenamed(String oldName, String newName);

  /// Operation toast after jj bookmark track; name is the remote bookmark (name@remote).
  ///
  /// In en, this message translates to:
  /// **'Started tracking {name}'**
  String toastBookmarkTracked(String name);

  /// Operation toast after jj bookmark untrack; name is the remote bookmark (name@remote).
  ///
  /// In en, this message translates to:
  /// **'Stopped tracking {name}'**
  String toastBookmarkUntracked(String name);

  /// Operation toast after jj bookmark forget; name is the bookmark name.
  ///
  /// In en, this message translates to:
  /// **'Forgot {name}'**
  String toastBookmarkForgot(String name);

  /// Operation toast after jj tag set made a new tag; names are tag names, target a change id.
  ///
  /// In en, this message translates to:
  /// **'Created tag {names} on {target}'**
  String toastTagSet(String names, String target);

  /// Operation toast after jj tag set --allow-move; names are tag names, target a change id.
  ///
  /// In en, this message translates to:
  /// **'Moved tag {names} to {target}'**
  String toastTagMoved(String names, String target);

  /// Operation toast after jj tag delete; names are tag names.
  ///
  /// In en, this message translates to:
  /// **'Deleted tag {names}'**
  String toastTagDeleted(String names);

  /// Operation toast after jj tag track; name is the remote tag (name@remote).
  ///
  /// In en, this message translates to:
  /// **'Started tracking tag {name}'**
  String toastTagTracked(String name);

  /// Operation toast after jj tag untrack; name is the remote tag (name@remote).
  ///
  /// In en, this message translates to:
  /// **'Stopped tracking tag {name}'**
  String toastTagUntracked(String name);

  /// Operation toast after a rule was added to an ignore file and no file left jj's tracking.
  ///
  /// In en, this message translates to:
  /// **'Ignored {rule}'**
  String toastIgnored(String rule);

  /// Operation toast after a rule was added to an ignore file and jj file untrack ran on count files.
  ///
  /// In en, this message translates to:
  /// **'Ignored {rule} · stopped tracking {count, plural, =1{1 file} other{{count} files}}'**
  String toastIgnoredStopped(String rule, int count);

  /// Operation toast after jj undo took back toastIgnoredStopped's jj file untrack; the line in the ignore file stays.
  ///
  /// In en, this message translates to:
  /// **'Tracked again. The rule {rule} stays.'**
  String toastTrackedAgain(String rule);

  /// Operation toast after jj undo; command is the jj command that was undone.
  ///
  /// In en, this message translates to:
  /// **'Undid {command}'**
  String toastUndid(String command);

  /// Operation toast after jj redo; command is the jj command that was redone.
  ///
  /// In en, this message translates to:
  /// **'Redid {command}'**
  String toastRedid(String command);

  /// Toast button that runs jj undo; also the button that takes back a switch of the whitespace mode that cleared the picks.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get toastUndo;

  /// Toast after switching the inspector diff to ignore whitespace (jj diff -w or -b) cleared the change's picked lines, because that view groups the lines into other parts.
  ///
  /// In en, this message translates to:
  /// **'Picks cleared — ignoring whitespace splits this change into different parts.'**
  String get toastPicksClearedIgnoring;

  /// Toast after switching the inspector diff back to show all whitespace (jj diff) cleared the change's picked lines, because that view groups the lines into other parts.
  ///
  /// In en, this message translates to:
  /// **'Picks cleared — showing all whitespace splits this change into different parts.'**
  String get toastPicksClearedShowing;

  /// Toast button that runs jj redo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get toastRedo;

  /// Toast button that runs the failed jj command again.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get toastRetry;

  /// Toast when Undo found that another program's jj operation came after Zanshin's.
  ///
  /// In en, this message translates to:
  /// **'Nothing undone — another operation came after it'**
  String get toastNothingUndone;

  /// Warn toast instead of the ignore dialog: every .gitignore that could take the rule is a link, which jj does not read, and the project has no other ignore file.
  ///
  /// In en, this message translates to:
  /// **'Nothing ignored — every .gitignore here is a link, and jj skips those.'**
  String get toastNoIgnoreFile;

  /// Warn toast when a confirmed delete or rename could not run; reason says why (another action runs, or the working copy is stale).
  ///
  /// In en, this message translates to:
  /// **'Nothing ran — {reason}'**
  String toastNothingRan(String reason);

  /// Toast when Redo found that another program's jj operation came after Zanshin's undo.
  ///
  /// In en, this message translates to:
  /// **'Nothing redone — another operation came after it'**
  String get toastNothingRedone;

  /// Warning in the toast of an Undo or Redo of several steps (the pushes of one click) that ended early because another operation was written after one of its steps.
  ///
  /// In en, this message translates to:
  /// **'Stopped after step {done} of {steps}: another operation came in between.'**
  String toastStepsStopped(int done, int steps);

  /// Toast when jj workspace update-stale failed; reason is jj's message or error code.
  ///
  /// In en, this message translates to:
  /// **'Updating the working copy failed — {reason}'**
  String toastStaleUpdateFailed(String reason);

  /// Toast in the project window after a project was created and opened with warnings; name is the project's.
  ///
  /// In en, this message translates to:
  /// **'Opened {name}'**
  String toastOpened(String name);

  /// Joins the last item of a list in a toast: a, b and c. Also joins each reason in toastPushSkippedNotReady to the ones before it: has no description and has conflicts and is private.
  ///
  /// In en, this message translates to:
  /// **'{head} and {last}'**
  String toastListAnd(String head, String last);

  /// Joins the items before the last of a list in a toast: a, b and c.
  ///
  /// In en, this message translates to:
  /// **'{head}, {next}'**
  String toastListComma(String head, String next);

  /// Menu bar: the File menu (Title Case, as the whole menu bar).
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get menuFile;

  /// Menu bar: the Edit menu.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get menuEdit;

  /// Menu bar: the View menu.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get menuView;

  /// Menu bar: the Change menu (jj verbs on the selected change, else @).
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get menuChange;

  /// Menu bar: the Go menu (scrolling and moving the selection in the graph).
  ///
  /// In en, this message translates to:
  /// **'Go'**
  String get menuGo;

  /// Menu bar: the Window menu.
  ///
  /// In en, this message translates to:
  /// **'Window'**
  String get menuWindow;

  /// Menu bar: the Help menu.
  ///
  /// In en, this message translates to:
  /// **'Help'**
  String get menuHelp;

  /// File menu: the submenu of recently opened projects.
  ///
  /// In en, this message translates to:
  /// **'Open Recent'**
  String get menuOpenRecent;

  /// File menu: closes the key window (the project window closes the project and shows Projects).
  ///
  /// In en, this message translates to:
  /// **'Close Window'**
  String get menuCloseWindow;

  /// Edit menu: undoes Zanshin's own latest jj operation; action names it.
  ///
  /// In en, this message translates to:
  /// **'Undo {action}'**
  String menuUndo(String action);

  /// Edit menu: Undo when there is no own operation to name, or in a text field.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get menuUndoPlain;

  /// Edit menu: redoes Zanshin's own latest undo; action names what is redone.
  ///
  /// In en, this message translates to:
  /// **'Redo {action}'**
  String menuRedo(String action);

  /// Edit menu: Redo when there is no own undo to name, or in a text field.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get menuRedoPlain;

  /// Edit menu: cuts the selected text.
  ///
  /// In en, this message translates to:
  /// **'Cut'**
  String get menuCut;

  /// Edit menu: copies the selected text.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get menuCopy;

  /// Edit menu: pastes into the focused field.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get menuPaste;

  /// Edit menu: selects all text in the focused field.
  ///
  /// In en, this message translates to:
  /// **'Select All'**
  String get menuSelectAll;

  /// Edit menu: focuses the search (the graph's, or the Projects window's while it is key).
  ///
  /// In en, this message translates to:
  /// **'Find'**
  String get menuFind;

  /// View menu: the Free graph layout.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get menuFree;

  /// View menu: the Compact graph layout.
  ///
  /// In en, this message translates to:
  /// **'Compact'**
  String get menuCompact;

  /// View menu: toggles detailed graph cards.
  ///
  /// In en, this message translates to:
  /// **'Detailed Cards'**
  String get menuDetailedCards;

  /// View menu: toggles grouping linear runs into stacks.
  ///
  /// In en, this message translates to:
  /// **'Group Stacks'**
  String get menuGroupStacks;

  /// View menu: opens the jj log Configurations window.
  ///
  /// In en, this message translates to:
  /// **'Edit Configurations…'**
  String get menuEditConfigurations;

  /// View menu: toggles the graph's minimap.
  ///
  /// In en, this message translates to:
  /// **'Show Minimap'**
  String get menuShowMinimap;

  /// View menu: reads the project and the graph again.
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get menuReload;

  /// View menu: the next larger zoom step, in every window.
  ///
  /// In en, this message translates to:
  /// **'Zoom In'**
  String get menuZoomIn;

  /// View menu: the next smaller zoom step, in every window.
  ///
  /// In en, this message translates to:
  /// **'Zoom Out'**
  String get menuZoomOut;

  /// View menu: back to 100 % zoom.
  ///
  /// In en, this message translates to:
  /// **'Actual Size'**
  String get menuActualSize;

  /// View menu: the full-screen item's title while the key window is not in full screen.
  ///
  /// In en, this message translates to:
  /// **'Enter Full Screen'**
  String get menuEnterFullScreen;

  /// View menu: the full-screen item's title while the key window is in full screen.
  ///
  /// In en, this message translates to:
  /// **'Exit Full Screen'**
  String get menuExitFullScreen;

  /// Change menu: jj new on the target change.
  ///
  /// In en, this message translates to:
  /// **'New Change'**
  String get menuNewChange;

  /// Change menu: edits the target change's description.
  ///
  /// In en, this message translates to:
  /// **'Describe…'**
  String get menuDescribe;

  /// Names a describe in Undo/Redo; target is @ or the change id.
  ///
  /// In en, this message translates to:
  /// **'Describe {target}'**
  String menuDescribeTarget(String target);

  /// Change menu: jj edit, without a target to name.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get menuChangeEdit;

  /// Change menu: jj edit on the target; target is the change id.
  ///
  /// In en, this message translates to:
  /// **'Edit {target}'**
  String menuChangeEditTarget(String target);

  /// Change menu: jj squash, without a target to name.
  ///
  /// In en, this message translates to:
  /// **'Squash into Parent'**
  String get menuSquash;

  /// Change menu: jj squash -r on the target; target is @ or the change id.
  ///
  /// In en, this message translates to:
  /// **'Squash {target} into Parent'**
  String menuSquashTarget(String target);

  /// Change menu: jj absorb --from, without a target to name.
  ///
  /// In en, this message translates to:
  /// **'Absorb into Ancestors'**
  String get menuAbsorb;

  /// Change menu: jj absorb --from the target; target is @ or the change id.
  ///
  /// In en, this message translates to:
  /// **'Absorb {target} into Ancestors'**
  String menuAbsorbTarget(String target);

  /// Undo/Redo menu name of a jj absorb --from; target is the change id.
  ///
  /// In en, this message translates to:
  /// **'Absorb {target}'**
  String menuAbsorbName(String target);

  /// Undo/Redo menu name of a jj rebase … -o; both are change ids.
  ///
  /// In en, this message translates to:
  /// **'Move {source} onto {target}'**
  String menuRebaseOnto(String source, String target);

  /// Undo/Redo menu name of a jj rebase -r … -A; both are change ids.
  ///
  /// In en, this message translates to:
  /// **'Insert {source} after {target}'**
  String menuRebaseAfter(String source, String target);

  /// Undo/Redo menu name of a jj rebase -r … -B; both are change ids.
  ///
  /// In en, this message translates to:
  /// **'Insert {source} before {target}'**
  String menuRebaseBefore(String source, String target);

  /// Undo/Redo menu name of a jj duplicate … -o; both are change ids.
  ///
  /// In en, this message translates to:
  /// **'Duplicate {source} onto {target}'**
  String menuDuplicateOnto(String source, String target);

  /// Undo/Redo menu name of a jj new with two or more parents (a drop's New merge change); first is the dropped change, second the target.
  ///
  /// In en, this message translates to:
  /// **'New Merge Change of {first} and {second}'**
  String menuNewMerge(String first, String second);

  /// Undo/Redo menu name of a jj commit; target is the committed change id.
  ///
  /// In en, this message translates to:
  /// **'Commit {target}'**
  String menuCommitTarget(String target);

  /// Undo/Redo menu name of a jj split; target is the split change id.
  ///
  /// In en, this message translates to:
  /// **'Split {target}'**
  String menuSplitTarget(String target);

  /// Undo/Redo menu name of the composer's Discard (jj restore); target is the change id.
  ///
  /// In en, this message translates to:
  /// **'Discard in {target}'**
  String menuDiscardTarget(String target);

  /// Change menu: jj revert, without a target to name.
  ///
  /// In en, this message translates to:
  /// **'Revert'**
  String get menuRevert;

  /// Change menu: jj revert on the target; target is the change id.
  ///
  /// In en, this message translates to:
  /// **'Revert {target}'**
  String menuRevertTarget(String target);

  /// Change menu: jj abandon, without a target to name.
  ///
  /// In en, this message translates to:
  /// **'Abandon'**
  String get menuAbandon;

  /// Change menu: jj abandon on the target; target is @ or the change id.
  ///
  /// In en, this message translates to:
  /// **'Abandon {target}'**
  String menuAbandonTarget(String target);

  /// Names a bookmark creation in Undo/Redo.
  ///
  /// In en, this message translates to:
  /// **'Create Bookmark {names}'**
  String menuBookmarkCreate(String names);

  /// Names a bookmark deletion in Undo/Redo.
  ///
  /// In en, this message translates to:
  /// **'Delete Bookmark {names}'**
  String menuBookmarkDelete(String names);

  /// Names a bookmark move in Undo/Redo.
  ///
  /// In en, this message translates to:
  /// **'Move Bookmark {names}'**
  String menuBookmarkMove(String names);

  /// Names a bookmark rename in Undo/Redo.
  ///
  /// In en, this message translates to:
  /// **'Rename Bookmark {names}'**
  String menuBookmarkRename(String names);

  /// Names jj bookmark track in Undo/Redo; name is the remote bookmark (name@remote).
  ///
  /// In en, this message translates to:
  /// **'Track {name}'**
  String menuBookmarkTrack(String name);

  /// Names jj bookmark untrack in Undo/Redo; name is the remote bookmark (name@remote).
  ///
  /// In en, this message translates to:
  /// **'Untrack {name}'**
  String menuBookmarkUntrack(String name);

  /// Names jj bookmark forget in Undo/Redo.
  ///
  /// In en, this message translates to:
  /// **'Forget Bookmark {name}'**
  String menuBookmarkForget(String name);

  /// Names jj tag set of a new tag in Undo/Redo.
  ///
  /// In en, this message translates to:
  /// **'Create Tag {names}'**
  String menuTagSet(String names);

  /// Names jj tag set --allow-move in Undo/Redo.
  ///
  /// In en, this message translates to:
  /// **'Move Tag {names}'**
  String menuTagMove(String names);

  /// Names jj tag delete in Undo/Redo.
  ///
  /// In en, this message translates to:
  /// **'Delete Tag {names}'**
  String menuTagDelete(String names);

  /// Names jj tag track in Undo/Redo; name is the remote tag (name@remote).
  ///
  /// In en, this message translates to:
  /// **'Track Tag {name}'**
  String menuTagTrack(String name);

  /// Names jj tag untrack in Undo/Redo; name is the remote tag (name@remote).
  ///
  /// In en, this message translates to:
  /// **'Untrack Tag {name}'**
  String menuTagUntrack(String name);

  /// Names jj file untrack in Undo/Redo; count is the number of files.
  ///
  /// In en, this message translates to:
  /// **'Stop Tracking {count, plural, =1{1 File} other{{count} Files}}'**
  String menuStopTracking(int count);

  /// Change menu: jj git fetch.
  ///
  /// In en, this message translates to:
  /// **'Fetch'**
  String get menuFetch;

  /// Change menu: opens the Push sheet.
  ///
  /// In en, this message translates to:
  /// **'Push…'**
  String get menuPush;

  /// Go menu: scrolls to the selected change.
  ///
  /// In en, this message translates to:
  /// **'Selection'**
  String get menuGoSelection;

  /// Go menu: scrolls to the working-copy change, @.
  ///
  /// In en, this message translates to:
  /// **'Working Copy (@)'**
  String get menuGoWorkingCopy;

  /// Go menu: selects the selected change's first parent.
  ///
  /// In en, this message translates to:
  /// **'Parent'**
  String get menuGoParent;

  /// Go menu: selects the selected change's first child.
  ///
  /// In en, this message translates to:
  /// **'Child'**
  String get menuGoChild;

  /// Help menu: the app's help; app is the product name.
  ///
  /// In en, this message translates to:
  /// **'{app} Help'**
  String menuAppHelp(String app);

  /// Help menu: opens jj's documentation in the browser; tool is jj's name.
  ///
  /// In en, this message translates to:
  /// **'{tool} Documentation ↗'**
  String menuToolDocumentation(String tool);

  /// Names a jj op restore in Undo/Redo; operation is jj's 12-digit short operation id.
  ///
  /// In en, this message translates to:
  /// **'Restore to {operation}'**
  String menuRestoreOperation(String operation);

  /// The rail item, its preview's and its pinned panel's title: the operation log.
  ///
  /// In en, this message translates to:
  /// **'Undo Timeline'**
  String get undoTimelineTitle;

  /// Undo Timeline: jj undo of the newest operation.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undoTimelineUndo;

  /// Undo Timeline: jj redo of Zanshin's own latest undo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get undoTimelineRedo;

  /// Undo Timeline row action: jj op restore to this operation.
  ///
  /// In en, this message translates to:
  /// **'Restore to here'**
  String get undoTimelineRestore;

  /// Undo Timeline row action: jj op show, what the operation changed.
  ///
  /// In en, this message translates to:
  /// **'Show changes'**
  String get undoTimelineShowChanges;

  /// Undo Timeline's operation view (jj op show): returns to the operation list.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get operationChangesBack;

  /// Undo Timeline's operation view: the project closed while jj op show was read, so there is nothing to show.
  ///
  /// In en, this message translates to:
  /// **'The project closed before its changes were read.'**
  String get operationChangesClosed;

  /// Undo Timeline's operation view: the operation has several parents, so jj op show prints no changes.
  ///
  /// In en, this message translates to:
  /// **'This operation merges several operations; jj shows no changes for it.'**
  String get operationChangesMerge;

  /// Undo Timeline's operation view: jj op show lists no changed commits, working copies, bookmarks or tags.
  ///
  /// In en, this message translates to:
  /// **'jj shows no changes for this operation.'**
  String get operationChangesNone;

  /// Undo Timeline's operation view: the selected commit's diff (as jj op show --patch shows it) changes no file.
  ///
  /// In en, this message translates to:
  /// **'No file changes'**
  String get operationChangesNoFiles;

  /// Why the Undo Timeline's actions are disabled: the project window shows no graph yet.
  ///
  /// In en, this message translates to:
  /// **'Available once the graph is shown'**
  String get undoTimelineNoRunner;

  /// Why the Undo Timeline's actions are disabled while another jj action runs.
  ///
  /// In en, this message translates to:
  /// **'Another action is running'**
  String get undoTimelineBusy;

  /// Why Undo is disabled: the operation before the newest is jj's root operation.
  ///
  /// In en, this message translates to:
  /// **'Undoing it would restore the root operation'**
  String get undoTimelineRootParent;

  /// Why Redo is disabled: Zanshin's own latest undo is not the newest operation.
  ///
  /// In en, this message translates to:
  /// **'Nothing to redo'**
  String get undoTimelineNothingToRedo;

  /// Undo Timeline: reading jj's operation log failed; detail is jj's error, verbatim.
  ///
  /// In en, this message translates to:
  /// **'The operation log could not be read: {detail}'**
  String undoTimelineLoadFailed(String detail);

  /// VoiceOver label of an Undo Timeline row: the operation's description and when it ran.
  ///
  /// In en, this message translates to:
  /// **'{description}, {when}'**
  String undoTimelineRow(String description, String when);

  /// VoiceOver label of an Undo Timeline row with the jj workspace the operation ran in.
  ///
  /// In en, this message translates to:
  /// **'{description}, {when}, workspace {workspace}'**
  String undoTimelineRowWorkspace(String description, String when, String workspace);

  /// The rail item, its preview's and its pinned panel's title: jj's bookmarks.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get bookmarksTitle;

  /// Bookmarks preview: how many rows the preview leaves out; a click pins the panel.
  ///
  /// In en, this message translates to:
  /// **'+{count} more'**
  String bookmarksMore(int count);

  /// Bookmarks: the repository has no bookmark; command is jj's command, verbatim.
  ///
  /// In en, this message translates to:
  /// **'No bookmarks yet. Create one with `{command}`.'**
  String bookmarksEmpty(String command);

  /// Bookmarks: reading jj's bookmark list failed; detail is jj's error, verbatim.
  ///
  /// In en, this message translates to:
  /// **'The bookmarks could not be read: {detail}'**
  String bookmarksLoadFailed(String detail);

  /// A bookmark row's tooltip and VoiceOver label: the bookmark and its state's long form.
  ///
  /// In en, this message translates to:
  /// **'{name} — {state}'**
  String bookmarksRow(String name, String state);

  /// Tooltip of the warning tag glyph at the end of a bookmark row whose name (or name@remote) a tag also has, and part of the row's VoiceOver label: jj resolves the name to the tag, so New change here starts on the tag's commit.
  ///
  /// In en, this message translates to:
  /// **'A tag is named {name} too. jj reads the name as the tag, so New change here starts on the tag’s commit, {id}.'**
  String bookmarksTagTwin(String name, String id);

  /// Bookmark row state, short: jj's (deleted) — a local bookmark deleted while it still tracks a remote.
  ///
  /// In en, this message translates to:
  /// **'deleted'**
  String get bookmarksStateDeletedShort;

  /// Bookmark row state, short: jj's (not created yet) — a tracked remote bookmark not pushed yet.
  ///
  /// In en, this message translates to:
  /// **'not created yet'**
  String get bookmarksStateNotCreatedShort;

  /// Bookmark row state, short: the target change is divergent (jj's term).
  ///
  /// In en, this message translates to:
  /// **'divergent'**
  String get bookmarksStateDivergentShort;

  /// Bookmark row state, long: a local bookmark no remote tracks.
  ///
  /// In en, this message translates to:
  /// **'local only'**
  String get bookmarksStateLocal;

  /// Bookmark row state, long: a remote bookmark that is not tracked.
  ///
  /// In en, this message translates to:
  /// **'remote only, not tracked'**
  String get bookmarksStateRemote;

  /// Bookmark row state, long: jj's (deleted).
  ///
  /// In en, this message translates to:
  /// **'deleted, still tracking a remote'**
  String get bookmarksStateDeleted;

  /// Bookmark row state, long: jj's (not created yet).
  ///
  /// In en, this message translates to:
  /// **'not created on the remote yet'**
  String get bookmarksStateNotCreated;

  /// Bookmark row state, long: the bookmark's target is a conflict (jj's term).
  ///
  /// In en, this message translates to:
  /// **'conflicted'**
  String get bookmarksStateConflicted;

  /// Bookmark row state, long: the target change is divergent (jj's term).
  ///
  /// In en, this message translates to:
  /// **'divergent'**
  String get bookmarksStateDivergent;

  /// Bookmark row state, long: same target as other (a remote for a local row, the local bookmark for a remote row).
  ///
  /// In en, this message translates to:
  /// **'in sync with {other}'**
  String bookmarksStateSynced(String other);

  /// Bookmark row state, long: it has count commits other lacks; count may end in + (at least).
  ///
  /// In en, this message translates to:
  /// **'ahead of {other} by {count}'**
  String bookmarksStateAhead(String other, String count);

  /// Bookmark row state, long: other has count commits it lacks; count may end in + (at least).
  ///
  /// In en, this message translates to:
  /// **'behind {other} by {count}'**
  String bookmarksStateBehind(String other, String count);

  /// Bookmark row state, long: both it and other have commits the other lacks.
  ///
  /// In en, this message translates to:
  /// **'diverged from {other}'**
  String bookmarksStateDiverged(String other);

  /// Bookmark row state, long: it points elsewhere than other, and jj gives no commit counts (always so for tags); jj log marks it with *.
  ///
  /// In en, this message translates to:
  /// **'differs from {other}'**
  String bookmarksStateDiffers(String other);

  /// Bookmark row state, long: a local bookmark whose tracked remote bookmark is not created yet.
  ///
  /// In en, this message translates to:
  /// **'not on {other} yet'**
  String bookmarksStateNotPushed(String other);

  /// Bookmark row button: jj bookmark track of an untracked remote bookmark.
  ///
  /// In en, this message translates to:
  /// **'Track'**
  String get bookmarksTrack;

  /// Bookmark row button: jj bookmark untrack of a tracked remote bookmark.
  ///
  /// In en, this message translates to:
  /// **'Untrack'**
  String get bookmarksUntrack;

  /// Why Track and Untrack are disabled while another jj action runs.
  ///
  /// In en, this message translates to:
  /// **'Another action is running'**
  String get bookmarksBusy;

  /// Placeholder and VoiceOver name of the filter field on top of the Bookmarks view.
  ///
  /// In en, this message translates to:
  /// **'Filter bookmarks'**
  String get bookmarksFilter;

  /// Bookmarks view: the filter matches no bookmark; query is the typed text.
  ///
  /// In en, this message translates to:
  /// **'No bookmark matches “{query}”.'**
  String bookmarksNoMatch(String query);

  /// The rail item, its preview's and its pinned panel's title: jj's tags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get tagsTitle;

  /// Tags: the repository has no tag; command is jj's command, verbatim.
  ///
  /// In en, this message translates to:
  /// **'No tags yet. Create one with `{command}`.'**
  String tagsEmpty(String command);

  /// Tags: reading jj's tag list failed; detail is jj's error, verbatim.
  ///
  /// In en, this message translates to:
  /// **'The tags could not be read: {detail}'**
  String tagsLoadFailed(String detail);

  /// Placeholder and VoiceOver name of the filter field on top of the Tags view.
  ///
  /// In en, this message translates to:
  /// **'Filter tags'**
  String get tagsFilter;

  /// Tags view: the filter matches no tag; query is the typed text.
  ///
  /// In en, this message translates to:
  /// **'No tag matches “{query}”.'**
  String tagsNoMatch(String query);

  /// Bookmark or tag row button and menu row: jj new on the bookmark or tag.
  ///
  /// In en, this message translates to:
  /// **'New change here'**
  String get refsNewHere;

  /// Bookmark or tag row button and menu row: deletes it, asking first when a remote tracks it.
  ///
  /// In en, this message translates to:
  /// **'Delete…'**
  String get refsDelete;

  /// Bookmark row menu: opens the name sheet for jj bookmark rename.
  ///
  /// In en, this message translates to:
  /// **'Rename…'**
  String get refsRename;

  /// Bookmark or tag row menu: copies its full name (name@remote for a remote row) as one shell word that a jj command reads.
  ///
  /// In en, this message translates to:
  /// **'Copy name'**
  String get refsCopyName;

  /// VoiceOver name of a bookmark or tag row's right-click menu.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get refsActions;

  /// Title of the sheet that asks where a deleted bookmark or tag should go.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String refDeleteTitle(String name);

  /// Delete sheet body for a bookmark; remotes are the remote names that track it, comma-joined.
  ///
  /// In en, this message translates to:
  /// **'The bookmark is also on {remotes}. Where should it go?'**
  String refDeleteBodyBookmark(String remotes);

  /// Delete sheet body for a tag; remotes are the remote names that track it, comma-joined.
  ///
  /// In en, this message translates to:
  /// **'The tag is also on {remotes}. Where should it go?'**
  String refDeleteBodyTag(String remotes);

  /// VoiceOver name of the delete sheet's choice group.
  ///
  /// In en, this message translates to:
  /// **'Where to delete'**
  String get refDeleteChoices;

  /// Delete sheet choice: forget it locally, the remotes keep it.
  ///
  /// In en, this message translates to:
  /// **'Only here — keep it on {remotes}'**
  String refDeleteOnlyHere(String remotes);

  /// Note under the delete sheet's Only here choice for a bookmark: jj bookmark forget untracks the remote copy at once.
  ///
  /// In en, this message translates to:
  /// **'Undo works. {remotes} keeps it; it stays here as an untracked remote bookmark.'**
  String refDeleteOnlyHereNote(String remotes);

  /// Note under the delete sheet's Only here choice for a tag: the untrack is its own operation, so Undo of the delete leaves it untracked.
  ///
  /// In en, this message translates to:
  /// **'{remotes} keeps it; it stays here as an untracked remote tag. Undo brings the tag back, still untracked.'**
  String refDeleteOnlyHereNoteTag(String remotes);

  /// Delete sheet choice (the default): delete it locally; the next push of the deletion removes it on the remotes.
  ///
  /// In en, this message translates to:
  /// **'Here, and on {remotes} when you push the deletion'**
  String refDeleteOnPush(String remotes);

  /// Note under the delete sheet's default choice.
  ///
  /// In en, this message translates to:
  /// **'Undo works until you push. A plain push skips deletions; the Push window offers to push them.'**
  String get refDeleteOnPushNote;

  /// Delete sheet choice: delete it and push the deletion at once.
  ///
  /// In en, this message translates to:
  /// **'Here and on {remotes} now'**
  String refDeleteNow(String remotes);

  /// Note under the delete sheet's Now choice for a bookmark; remotes are the remote names, comma-joined, and count is how many they are.
  ///
  /// In en, this message translates to:
  /// **'Can’t be undone: {remotes} {count, plural, =1{loses} other{lose}} the bookmark.'**
  String refDeleteNowNoteBookmark(String remotes, int count);

  /// Note under the delete sheet's Now choice for a tag; remotes are the remote names, comma-joined, and count is how many they are.
  ///
  /// In en, this message translates to:
  /// **'Can’t be undone: {remotes} {count, plural, =1{loses} other{lose}} the tag.'**
  String refDeleteNowNoteTag(String remotes, int count);

  /// Mark beside the delete sheet's default choice.
  ///
  /// In en, this message translates to:
  /// **'default'**
  String get refDeleteDefault;

  /// The delete sheet's confirm button.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get refDeleteConfirm;

  /// Title of the dialog that adds a rule to an ignore file; name is the clicked file's or folder's name.
  ///
  /// In en, this message translates to:
  /// **'Ignore {name}'**
  String ignoreTitle(String name);

  /// Ignore dialog: label of the row that says which files the rule names.
  ///
  /// In en, this message translates to:
  /// **'Ignore'**
  String get ignoreWhat;

  /// VoiceOver name of the ignore dialog's choice group.
  ///
  /// In en, this message translates to:
  /// **'What to ignore'**
  String get ignoreWhatChoices;

  /// Ignore dialog choice: the rule names the clicked file alone.
  ///
  /// In en, this message translates to:
  /// **'Only this file'**
  String get ignoreOnlyFile;

  /// Ignore dialog choice: every file with this name in the project (or in every project, for the global file).
  ///
  /// In en, this message translates to:
  /// **'Files named {name} anywhere'**
  String ignoreNamed(String name);

  /// Ignore dialog choice while the rule goes to a folder's own ignore file; folder ends with a slash.
  ///
  /// In en, this message translates to:
  /// **'Files named {name} in {folder} and below'**
  String ignoreNamedBelow(String name, String folder);

  /// Ignore dialog choice: every file with this extension, or with these two (*.g.dart).
  ///
  /// In en, this message translates to:
  /// **'All {pattern} files anywhere'**
  String ignoreKind(String pattern);

  /// Ignore dialog choice while the rule goes to a folder's own ignore file; folder ends with a slash.
  ///
  /// In en, this message translates to:
  /// **'All {pattern} files in {folder} and below'**
  String ignoreKindBelow(String pattern, String folder);

  /// Ignore dialog choice: the files with this extension in the clicked file's folder, not in folders below it; folder ends with a slash.
  ///
  /// In en, this message translates to:
  /// **'All {pattern} files directly in {folder}'**
  String ignoreKindHere(String pattern, String folder);

  /// Ignore dialog choice: ignoreKindHere for a file in the project's own folder.
  ///
  /// In en, this message translates to:
  /// **'All {pattern} files directly in the project’s folder'**
  String ignoreKindInRoot(String pattern);

  /// Ignore dialog choice: the folder with everything in it; folder ends with a slash.
  ///
  /// In en, this message translates to:
  /// **'The folder {folder}'**
  String ignoreFolder(String folder);

  /// Ignore dialog choice: a rule the user types; also the VoiceOver name of its field.
  ///
  /// In en, this message translates to:
  /// **'Pattern'**
  String get ignorePattern;

  /// Ignore dialog: label of the list of ignore files the rule can go to.
  ///
  /// In en, this message translates to:
  /// **'Add to'**
  String get ignorePlace;

  /// Ignore file in the project's own folder.
  ///
  /// In en, this message translates to:
  /// **'.gitignore in the project'**
  String get ignorePlaceProject;

  /// Ignore file in the folder that holds the clicked file; folder ends with a slash.
  ///
  /// In en, this message translates to:
  /// **'.gitignore in {folder}'**
  String ignorePlaceFolder(String folder);

  /// The ignore file inside the Git directory, named by its path.
  ///
  /// In en, this message translates to:
  /// **'{path} (not committed)'**
  String ignorePlaceExclude(String path);

  /// The user's ignore file for all repositories, named by its path.
  ///
  /// In en, this message translates to:
  /// **'Global ignore file ({path})'**
  String ignorePlaceGlobal(String path);

  /// Ignore dialog: what a rule in a .gitignore means.
  ///
  /// In en, this message translates to:
  /// **'Committed with the project.'**
  String get ignoreNoteProject;

  /// Ignore dialog: what a rule in the Git directory's exclude file means.
  ///
  /// In en, this message translates to:
  /// **'Holds in this repository only.'**
  String get ignoreNoteExclude;

  /// Ignore dialog: what a rule in the global ignore file means.
  ///
  /// In en, this message translates to:
  /// **'Holds in all repositories on this Mac.'**
  String get ignoreNoteGlobal;

  /// Ignore dialog: label of the exact line the dialog writes.
  ///
  /// In en, this message translates to:
  /// **'Rule'**
  String get ignoreRule;

  /// Ignore dialog: label of the list of tracked files the rule matches.
  ///
  /// In en, this message translates to:
  /// **'Stop tracking'**
  String get ignoreStop;

  /// VoiceOver name of a matched file's checkbox.
  ///
  /// In en, this message translates to:
  /// **'Stop tracking {path}'**
  String ignoreStopFile(String path);

  /// VoiceOver name of the checkbox over a group of matched files; group is ignoreNew or ignoreCommitted.
  ///
  /// In en, this message translates to:
  /// **'Stop tracking all: {group}'**
  String ignoreStopAll(String group);

  /// Ignore dialog: heading of the matched files no parent of the working copy has (@ is jj's symbol).
  ///
  /// In en, this message translates to:
  /// **'New in @'**
  String get ignoreNew;

  /// Ignore dialog: heading of the matched files a parent of the working copy has.
  ///
  /// In en, this message translates to:
  /// **'Committed'**
  String get ignoreCommitted;

  /// Ignore dialog: how many files of a group are checked.
  ///
  /// In en, this message translates to:
  /// **'{count} of {total}'**
  String ignoreCount(int count, int total);

  /// Ignore dialog: note while a matched file is not checked.
  ///
  /// In en, this message translates to:
  /// **'jj keeps tracking the files you don’t pick, despite the rule.'**
  String get ignoreKept;

  /// Ignore dialog: shown instead of the list of matched files (@ is jj's symbol).
  ///
  /// In en, this message translates to:
  /// **'No file in @ matches. The rule holds for new files.'**
  String get ignoreNoMatch;

  /// Ignore dialog: warning while one committed file is checked (@ is jj's symbol).
  ///
  /// In en, this message translates to:
  /// **'{path} is already committed. @ will record it as deleted, so others lose it when they pull. Your copy stays, until you move to an older change and back.'**
  String ignoreWarnOne(String path);

  /// Ignore dialog: warning while two or more committed files are checked (@ is jj's symbol).
  ///
  /// In en, this message translates to:
  /// **'{count} files are already committed. @ will record them as deleted, so others lose them when they pull. Your copy stays, until you move to an older change and back.'**
  String ignoreWarnMany(int count);

  /// The ignore dialog's confirm button.
  ///
  /// In en, this message translates to:
  /// **'Ignore'**
  String get ignoreConfirm;

  /// The ignore dialog's confirm button while a committed file is checked.
  ///
  /// In en, this message translates to:
  /// **'Ignore and stop tracking'**
  String get ignoreConfirmStop;

  /// Why a push from the delete sheet did not run; shown inside toastPushFailed.
  ///
  /// In en, this message translates to:
  /// **'another fetch or push is running'**
  String get toastPushBusy;

  /// Error toast when a push run from the delete sheet failed, or one that leaving the project waited for. detail says why: jj's text, verbatim, or a sentence of the app; when git failed, git's lines without jj's line above them.
  ///
  /// In en, this message translates to:
  /// **'The push failed: {detail}'**
  String toastPushFailed(String detail);

  /// Card menu row: jj new on the change.
  ///
  /// In en, this message translates to:
  /// **'New change on top'**
  String get cardMenuNewOnTop;

  /// Card menu row: jj new -A, a new change inserted after this one.
  ///
  /// In en, this message translates to:
  /// **'Insert after'**
  String get cardMenuInsertAfter;

  /// Card menu row: jj new -B, a new change inserted before this one.
  ///
  /// In en, this message translates to:
  /// **'Insert before'**
  String get cardMenuInsertBefore;

  /// Card menu row: jj edit, making the change the working copy.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get cardMenuEdit;

  /// Why the card menu's Edit is disabled on the working copy.
  ///
  /// In en, this message translates to:
  /// **'Already the working copy'**
  String get cardMenuEditAlready;

  /// Card menu row: opens the inspector's describe form for the change.
  ///
  /// In en, this message translates to:
  /// **'Describe…'**
  String get cardMenuDescribe;

  /// Card menu row: jj squash -r, the change folded into its parent.
  ///
  /// In en, this message translates to:
  /// **'Squash into parent'**
  String get cardMenuSquash;

  /// Card menu row: jj absorb --from, each hunk moved into the earlier change that last changed its lines.
  ///
  /// In en, this message translates to:
  /// **'Absorb into ancestors'**
  String get cardMenuAbsorb;

  /// Why the card menu's Squash into parent is disabled on a merge.
  ///
  /// In en, this message translates to:
  /// **'A merge has more than one parent'**
  String get cardMenuSquashMerge;

  /// Why the card menu's Squash into parent is disabled when the parent is immutable.
  ///
  /// In en, this message translates to:
  /// **'The parent is immutable'**
  String get cardMenuSquashParentImmutable;

  /// Card menu row: the submenu that copies the change id or the description.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get cardMenuCopy;

  /// Card menu Copy submenu row: copies the full change id.
  ///
  /// In en, this message translates to:
  /// **'Change ID'**
  String get cardMenuCopyChangeId;

  /// Card menu Copy submenu row: copies the full description.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get cardMenuCopyDescription;

  /// Card menu row: jj revert -r <id> -B @.
  ///
  /// In en, this message translates to:
  /// **'Revert'**
  String get cardMenuRevert;

  /// Why the card menu's Revert is disabled on the working copy.
  ///
  /// In en, this message translates to:
  /// **'The revert lands below @ — @ itself can’t be reverted'**
  String get cardMenuRevertAt;

  /// Why the card menu's Revert is disabled on a change that is not an ancestor of the working copy.
  ///
  /// In en, this message translates to:
  /// **'The revert lands below @ — only changes in @’s history'**
  String get cardMenuRevertNotAncestor;

  /// Why the card menu's Revert is disabled on an empty change.
  ///
  /// In en, this message translates to:
  /// **'Nothing to revert — the change is empty'**
  String get cardMenuRevertEmpty;

  /// Card menu row: jj abandon.
  ///
  /// In en, this message translates to:
  /// **'Abandon'**
  String get cardMenuAbandon;

  /// Card menu note on an immutable change, while its reason is loading or unknown.
  ///
  /// In en, this message translates to:
  /// **'Immutable'**
  String get cardMenuImmutable;

  /// Card menu note on an immutable change once the reason is known; the reason is jj's revset term, verbatim.
  ///
  /// In en, this message translates to:
  /// **'Immutable · {reason}'**
  String cardMenuImmutableReason(String reason);

  /// Card menu row on an immutable change: opens the immutable-commits settings.
  ///
  /// In en, this message translates to:
  /// **'Immutable commits…'**
  String get cardMenuImmutableCommits;

  /// Card menu header subject of a change without a description, as jj prints it.
  ///
  /// In en, this message translates to:
  /// **'(no description set)'**
  String get cardMenuNoDescription;

  /// Card menu row: creates a bookmark on this change, asking for its name.
  ///
  /// In en, this message translates to:
  /// **'Create bookmark here…'**
  String get cardMenuCreateBookmark;

  /// Card menu and tag popover row: creates a tag on this change, asking for its name.
  ///
  /// In en, this message translates to:
  /// **'Create tag here…'**
  String get cardMenuCreateTag;

  /// VoiceOver name of a card's tag popover.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get tagMenuLabel;

  /// Tag popover row state: the remotes that hold the tag, comma-separated.
  ///
  /// In en, this message translates to:
  /// **'on {remotes}'**
  String tagMenuOnRemotes(String remotes);

  /// Tag popover row state: no remote holds the tag.
  ///
  /// In en, this message translates to:
  /// **'local only'**
  String get tagMenuLocalOnly;

  /// Tag popover row state and disabled reason until the tag list is read.
  ///
  /// In en, this message translates to:
  /// **'Reading tags…'**
  String get tagMenuReading;

  /// Tag popover row state and disabled reason after the tag list could not be read.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t read the tags'**
  String get tagMenuReadFailed;

  /// Tag popover row: moves an existing tag to this change.
  ///
  /// In en, this message translates to:
  /// **'Move existing here…'**
  String get tagMenuMoveHere;

  /// Name sheet title: a new tag on the change.
  ///
  /// In en, this message translates to:
  /// **'Create tag here'**
  String get nameSheetCreateTagTitle;

  /// Name sheet title: an existing tag moved to the change.
  ///
  /// In en, this message translates to:
  /// **'Move a tag here'**
  String get nameSheetMoveTagHereTitle;

  /// Name sheet field label: a tag name.
  ///
  /// In en, this message translates to:
  /// **'Tag name'**
  String get nameSheetTagNameLabel;

  /// VoiceOver name of a card's bookmark popover.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get bookmarkMenuLabel;

  /// Bookmark popover row: renames the local bookmark.
  ///
  /// In en, this message translates to:
  /// **'Rename…'**
  String get bookmarkMenuRename;

  /// Bookmark popover row: moves the local bookmark to another revision.
  ///
  /// In en, this message translates to:
  /// **'Move to…'**
  String get bookmarkMenuMoveTo;

  /// Bookmark popover row: deletes the local bookmark.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get bookmarkMenuDelete;

  /// Why Track / Untrack is disabled until the bookmark list is read.
  ///
  /// In en, this message translates to:
  /// **'Reading bookmarks…'**
  String get bookmarkMenuReading;

  /// Why Track / Untrack is disabled after the bookmark list could not be read.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t read the bookmarks'**
  String get bookmarkMenuReadFailed;

  /// Bookmark popover row: creates a bookmark on this change.
  ///
  /// In en, this message translates to:
  /// **'Create bookmark here…'**
  String get bookmarkMenuCreate;

  /// Bookmark popover row: moves an existing bookmark to this change.
  ///
  /// In en, this message translates to:
  /// **'Move existing here…'**
  String get bookmarkMenuMoveHere;

  /// Name sheet title: renaming a bookmark.
  ///
  /// In en, this message translates to:
  /// **'Rename {name}'**
  String nameSheetRenameTitle(String name);

  /// Name sheet title: moving a bookmark to a revision.
  ///
  /// In en, this message translates to:
  /// **'Move {name} to'**
  String nameSheetMoveToTitle(String name);

  /// Name sheet title: a new bookmark on the change.
  ///
  /// In en, this message translates to:
  /// **'Create bookmark here'**
  String get nameSheetCreateTitle;

  /// Name sheet title: an existing bookmark moved to the change.
  ///
  /// In en, this message translates to:
  /// **'Move a bookmark here'**
  String get nameSheetMoveHereTitle;

  /// Name sheet field label: a bookmark name.
  ///
  /// In en, this message translates to:
  /// **'Bookmark name'**
  String get nameSheetNameLabel;

  /// Name sheet field label: the revision a bookmark moves to.
  ///
  /// In en, this message translates to:
  /// **'Revision'**
  String get nameSheetRevisionLabel;

  /// Name popover and move picker: the dim line under the title naming the change the verb acts on; the change's subject follows it.
  ///
  /// In en, this message translates to:
  /// **'on {id}'**
  String nameSheetOn(String id);

  /// Name popover and move picker footer: the keys, left of the small confirm button. verb is the confirm button's label.
  ///
  /// In en, this message translates to:
  /// **'↩ {verb} · Esc cancels'**
  String nameSheetHint(String verb);

  /// Name sheet confirm button: jj bookmark rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get nameSheetRename;

  /// Name sheet confirm button: jj bookmark move.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get nameSheetMove;

  /// Name sheet confirm button: jj bookmark create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get nameSheetCreate;

  /// Name sheet note under a bookmark or tag name field after characters git refuses were replaced with _.
  ///
  /// In en, this message translates to:
  /// **'Spaces and ~ ^ : ? * [ \\ become _'**
  String get nameSheetReplaced;

  /// Story 11.30: Create tag here… warning when the typed tag would make commits immutable that revsets.git-sign-on-push names for signing; the tag can still be set.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Tagging makes 1 commit immutable that revsets.git-sign-on-push names for signing: a later push skips it, so it goes out without the signature. Push first, then tag.} other{Tagging makes {count} commits immutable that revsets.git-sign-on-push names for signing: a later push skips them, so they go out without the signature. Push first, then tag.}}'**
  String nameSheetUnsigned(int count);

  /// Story 11.30: tag move picker warning when the picked tag would make commits immutable that revsets.git-sign-on-push names for signing; the move still runs.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Moving the tag here makes 1 commit immutable that revsets.git-sign-on-push names for signing: a later push skips it, so it goes out without the signature. Push first, then move the tag.} other{Moving the tag here makes {count} commits immutable that revsets.git-sign-on-push names for signing: a later push skips them, so they go out without the signature. Push first, then move the tag.}}'**
  String moveSheetUnsigned(int count);

  /// Bookmark or tag name error: the whole name is this text.
  ///
  /// In en, this message translates to:
  /// **'Must not be “{text}” alone'**
  String refNameAlone(String text);

  /// Bookmark or tag name error: the name starts with this text.
  ///
  /// In en, this message translates to:
  /// **'Must not start with “{text}”'**
  String refNameStart(String text);

  /// Bookmark or tag name error: the name ends with this text.
  ///
  /// In en, this message translates to:
  /// **'Must not end with “{text}”'**
  String refNameEnd(String text);

  /// Bookmark or tag name error: the name contains this text.
  ///
  /// In en, this message translates to:
  /// **'Must not contain “{text}”'**
  String refNameContain(String text);

  /// Move picker: no ref exists that could move to this change; kind is tag or bookmark.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, tag{No tag to move} other{No bookmark to move}}'**
  String moveSheetNothing(String kind);

  /// Move picker row pill: the move is not a fast-forward; direction is backwards or sideways.
  ///
  /// In en, this message translates to:
  /// **'{direction, select, sideways{sideways} other{backwards}}'**
  String moveSheetDirection(String direction);

  /// Move picker: tooltip of the backwards or sideways pill. jj moves the bookmark anyway and warns that it moved backwards or sideways.
  ///
  /// In en, this message translates to:
  /// **'jj moves it there and shows a warning.'**
  String get moveSheetDirectionTooltip;

  /// Move picker: what VoiceOver hears when the keyboard moves to a row with the backwards or sideways pill, or to one that jj refuses to move; name is the bookmark's, note the pill's word or jj's reason. Any other row is its name alone.
  ///
  /// In en, this message translates to:
  /// **'{name}, {note}'**
  String moveSheetRowSpoken(String name, String note);

  /// Move picker row: the change the ref is on now; id is its short change id, subject its first line (may be empty).
  ///
  /// In en, this message translates to:
  /// **'now on {id} {subject}'**
  String moveSheetNowOn(String id, String subject);

  /// Move picker for tags: note under the list; flag is jj's flag, verbatim.
  ///
  /// In en, this message translates to:
  /// **'A tag that already exists moves only with {flag}.'**
  String moveSheetTagNote(String flag);

  /// Move picker for tags: warning when the picked tag is on a remote.
  ///
  /// In en, this message translates to:
  /// **'{name} is on {remote} — moving it changes a published tag. Anyone who fetched it keeps the old one; your next push of the tag moves it on {remote} too.'**
  String moveSheetPublished(String name, String remote);

  /// The jj log Configurations window's title (Story 10.22).
  ///
  /// In en, this message translates to:
  /// **'jj log Configurations'**
  String get revsetConfigsTitle;

  /// A jj log configuration whose name is empty, in the list and the search menu.
  ///
  /// In en, this message translates to:
  /// **'Unnamed'**
  String get revsetConfigsUnnamed;

  /// The name a configuration added with Add configuration gets.
  ///
  /// In en, this message translates to:
  /// **'New configuration'**
  String get revsetConfigsNewName;

  /// The name of a duplicated configuration.
  ///
  /// In en, this message translates to:
  /// **'{name} copy'**
  String revsetConfigsCopyName(String name);

  /// The list toolbar's add button and the empty list's action.
  ///
  /// In en, this message translates to:
  /// **'Add configuration'**
  String get revsetConfigsAdd;

  /// The list toolbar's remove button.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get revsetConfigsRemove;

  /// The list toolbar's duplicate button.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get revsetConfigsDuplicate;

  /// The list toolbar's move-up button.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get revsetConfigsMoveUp;

  /// The list toolbar's move-down button.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get revsetConfigsMoveDown;

  /// The list's section over jj log and all(); shown as written, in the caps label style.
  ///
  /// In en, this message translates to:
  /// **'BUILT-IN'**
  String get revsetConfigsBuiltIn;

  /// The list's section over the user's configurations; shown as written, in the caps label style.
  ///
  /// In en, this message translates to:
  /// **'CUSTOM'**
  String get revsetConfigsCustom;

  /// A built-in entry's read-only description in the editor.
  ///
  /// In en, this message translates to:
  /// **'Built-in · {detail}'**
  String revsetConfigsBuiltInDetail(String detail);

  /// The editor while no configuration is selected and none exists.
  ///
  /// In en, this message translates to:
  /// **'No custom configurations yet.'**
  String get revsetConfigsEmpty;

  /// The editor's name field label.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get revsetConfigsName;

  /// The editor's Default configuration switch row.
  ///
  /// In en, this message translates to:
  /// **'Default configuration'**
  String get revsetConfigsDefaultSearch;

  /// The Default configuration row's hint.
  ///
  /// In en, this message translates to:
  /// **'Listed first in the search menu — ✕ in the search field returns to it'**
  String get revsetConfigsDefaultHint;

  /// The Default configuration row's hint for jj log while it is the default (the switch is locked on).
  ///
  /// In en, this message translates to:
  /// **'Used whenever no other configuration is the default'**
  String get revsetConfigsDefaultLockedHint;

  /// The editor's rules block label.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get revsetConfigsFilters;

  /// VoiceOver label of the Match all / Match any control.
  ///
  /// In en, this message translates to:
  /// **'Combine'**
  String get revsetConfigsCombine;

  /// Rules joined with jj's & (every rule must match).
  ///
  /// In en, this message translates to:
  /// **'Match all &'**
  String get revsetConfigsMatchAll;

  /// Rules joined with jj's | (any rule may match).
  ///
  /// In en, this message translates to:
  /// **'Match any |'**
  String get revsetConfigsMatchAny;

  /// A rule's negation chip while it includes its matches.
  ///
  /// In en, this message translates to:
  /// **'is'**
  String get revsetConfigsIs;

  /// A rule's negation chip while it excludes its matches (jj's ~).
  ///
  /// In en, this message translates to:
  /// **'~ not'**
  String get revsetConfigsNot;

  /// Tooltip of a negated rule's chip.
  ///
  /// In en, this message translates to:
  /// **'Negated (~) — click to include'**
  String get revsetConfigsNotOnTooltip;

  /// Tooltip of a rule's negation chip while it includes its matches.
  ///
  /// In en, this message translates to:
  /// **'Click to exclude matches (~)'**
  String get revsetConfigsNotOffTooltip;

  /// VoiceOver label of a rule's function picker.
  ///
  /// In en, this message translates to:
  /// **'Function'**
  String get revsetConfigsFunction;

  /// VoiceOver label of a rule's match-mode picker.
  ///
  /// In en, this message translates to:
  /// **'Match'**
  String get revsetConfigsMatch;

  /// A rule's match mode; fileGlob is the files glob.
  ///
  /// In en, this message translates to:
  /// **'{mode, select, substring{contains} exact{is exactly} glob{matches glob} regex{matches regex} prefix{path or folder} file{exact file} fileGlob{glob} other{glob}}'**
  String revsetConfigsMode(String mode);

  /// What a rule function matches: the function picker's and add chips' tooltip and the value's placeholder for the text functions (files and revset show an example instead); other is files; revset is a raw revset rule.
  ///
  /// In en, this message translates to:
  /// **'{fn, select, author{Author name or email} committer{Committer name or email} mine{Changes authored by your user.email} subject{First line of the description} description{Full description text} revset{Any revset, as jj log -r takes it} other{Changes touching these paths}}'**
  String revsetConfigsHint(String fn);

  /// Second line under a raw revset rule's jj error, as jj words its similarity hint; names are jj's candidates, each in backticks, comma-separated.
  ///
  /// In en, this message translates to:
  /// **'Did you mean {names}?'**
  String revsetConfigsDidYouMean(String names);

  /// Tooltip of a text rule's Aa toggle (jj's -i).
  ///
  /// In en, this message translates to:
  /// **'Case-insensitive (-i)'**
  String get revsetConfigsCaseInsensitive;

  /// A rule row's remove button.
  ///
  /// In en, this message translates to:
  /// **'Remove filter'**
  String get revsetConfigsRemoveFilter;

  /// A configuration without rules; expression is all().
  ///
  /// In en, this message translates to:
  /// **'No filters — shows every change ({expression}).'**
  String revsetConfigsNoFilters(String expression);

  /// A mine() rule, before the project's user.email (bold) and jj's key · user.email.
  ///
  /// In en, this message translates to:
  /// **'authored by'**
  String get revsetConfigsAuthoredBy;

  /// The command preview's label.
  ///
  /// In en, this message translates to:
  /// **'Command'**
  String get revsetConfigsCommand;

  /// After the bold match count in the command preview; total is the shown graph's count.
  ///
  /// In en, this message translates to:
  /// **' of {total} changes match'**
  String revsetConfigsMatchesOf(String total);

  /// Copies the previewed jj command.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get revsetConfigsCopy;

  /// The Copy link for a moment after copying.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get revsetConfigsCopied;

  /// The footer link to jj's revset documentation.
  ///
  /// In en, this message translates to:
  /// **'Revset reference ↗'**
  String get revsetConfigsReference;

  /// The footer's Cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get revsetConfigsCancel;

  /// The footer's Apply: saves without closing.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get revsetConfigsApply;

  /// The footer's OK: saves, shows the selected entry and closes.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get revsetConfigsOk;

  /// The sheet before unsaved configuration edits are dropped.
  ///
  /// In en, this message translates to:
  /// **'Discard your edits?'**
  String get revsetConfigsDiscardTitle;

  /// The Discard your edits? sheet's body.
  ///
  /// In en, this message translates to:
  /// **'Your edits to the configurations haven’t been applied. Cancel keeps them here.'**
  String get revsetConfigsDiscardBody;

  /// The Discard your edits? sheet's destructive button.
  ///
  /// In en, this message translates to:
  /// **'Discard edits'**
  String get revsetConfigsDiscard;

  /// The Settings window's title (Window menu, Mission Control) on the General tab and the user's config file page.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsWindowTitle;

  /// The Settings window's title (Window menu, Mission Control) while it shows a project's settings: its tab, its Immutable commits page or its config file page.
  ///
  /// In en, this message translates to:
  /// **'{project} Settings'**
  String settingsWindowTitleProject(String project);

  /// The Settings window's General tab, and the back button of its Config file page.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get settingsTabGeneral;

  /// The Settings window's Project tab while no project is open.
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get settingsTabProject;

  /// VoiceOver name of the Settings window's tabs.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTabsLabel;

  /// Why the Settings window's Project tab is disabled.
  ///
  /// In en, this message translates to:
  /// **'Open a project first'**
  String get settingsOpenProjectFirst;

  /// The General tab's scope line, followed by the user config file's path; app is Zanshin, shown semibold.
  ///
  /// In en, this message translates to:
  /// **'For {app} on this Mac · jj settings go to'**
  String settingsScopeGeneral(String app);

  /// The Project tab's scope line, followed by the repo config file's path; name is shown semibold.
  ///
  /// In en, this message translates to:
  /// **'For {name} only ·'**
  String settingsScopeProject(String name);

  /// The Settings window's footer; viewOptions is settingsFooterViewOptions, shown bold.
  ///
  /// In en, this message translates to:
  /// **'How the graph looks lives with the graph: {viewOptions} in the toolbar.'**
  String settingsFooter(String viewOptions);

  /// The toolbar button the Settings footer names (bold).
  ///
  /// In en, this message translates to:
  /// **'View options'**
  String get settingsFooterViewOptions;

  /// VoiceOver name of a Settings page's back button.
  ///
  /// In en, this message translates to:
  /// **'Back to {name}'**
  String settingsBackTo(String name);

  /// A jj row's hint when its value comes from another config layer; scope is jj's layer name (user, repo, …), shown as it is but for repo.
  ///
  /// In en, this message translates to:
  /// **'From {scope, select, repo{repository} other{{scope}}} config'**
  String settingsFromScope(String scope);

  /// After an identity write: the working copy's author still differs; command is jj's command, verbatim.
  ///
  /// In en, this message translates to:
  /// **'@ keeps the author {name} <{email}>. {command} changes it.'**
  String settingsAuthorFact(String name, String email, String command);

  /// Settings › General group heading.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// Settings › General › Appearance row.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get settingsTheme;

  /// The light theme.
  ///
  /// In en, this message translates to:
  /// **'Paper'**
  String get settingsThemePaper;

  /// The dark theme.
  ///
  /// In en, this message translates to:
  /// **'Night'**
  String get settingsThemeNight;

  /// The theme follows macOS.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get settingsThemeAuto;

  /// Settings › General › Appearance row: the space between rows and cards.
  ///
  /// In en, this message translates to:
  /// **'Density'**
  String get settingsDensity;

  /// Hint under the Density row.
  ///
  /// In en, this message translates to:
  /// **'Space between rows and cards. Text keeps its size.'**
  String get settingsDensityHint;

  /// Density choice: the default spacing.
  ///
  /// In en, this message translates to:
  /// **'Compact'**
  String get settingsDensityCompact;

  /// Density choice: one step more space.
  ///
  /// In en, this message translates to:
  /// **'Balanced'**
  String get settingsDensityBalanced;

  /// Density choice: two steps more space.
  ///
  /// In en, this message translates to:
  /// **'Comfy'**
  String get settingsDensityComfy;

  /// Settings › General › Appearance row: how big everything is, in every window.
  ///
  /// In en, this message translates to:
  /// **'Zoom'**
  String get settingsZoom;

  /// Hint under the Zoom row; the shortcuts of View › Zoom In, Zoom Out and Actual Size.
  ///
  /// In en, this message translates to:
  /// **'Text and everything with it, in every window. ⌘+ ⌘− ⌘0'**
  String get settingsZoomHint;

  /// A Zoom choice other than 100: the percentage.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String settingsZoomStep(int percent);

  /// The Zoom choice 100, the default.
  ///
  /// In en, this message translates to:
  /// **'100% (Actual Size)'**
  String get settingsZoomActualSize;

  /// Settings › General › Appearance row.
  ///
  /// In en, this message translates to:
  /// **'Accent colour'**
  String get settingsAccent;

  /// The Accent colour row's hint.
  ///
  /// In en, this message translates to:
  /// **'Selection, focus and controls take the colour from System Settings › Appearance. Gold stays with @ and the primary action.'**
  String get settingsAccentHint;

  /// Accent colour choice: the macOS accent.
  ///
  /// In en, this message translates to:
  /// **'Follow macOS'**
  String get settingsAccentMacOS;

  /// Accent colour choice: Zanshin's own colour.
  ///
  /// In en, this message translates to:
  /// **'Zanshin'**
  String get settingsAccentZanshin;

  /// Settings › General › Appearance row: the delay before a tooltip shows.
  ///
  /// In en, this message translates to:
  /// **'Show tooltips after'**
  String get settingsTooltipShow;

  /// The Show tooltips after row's hint.
  ///
  /// In en, this message translates to:
  /// **'How long the pointer rests on a control before its tooltip shows.'**
  String get settingsTooltipShowHint;

  /// Settings › General › Appearance row: the time after which a shown tooltip hides by itself.
  ///
  /// In en, this message translates to:
  /// **'Hide tooltips after'**
  String get settingsTooltipHide;

  /// The Hide tooltips after row's hint.
  ///
  /// In en, this message translates to:
  /// **'Even while the pointer stays. Leave the control and come back to see it again.'**
  String get settingsTooltipHideHint;

  /// Hide tooltips after choice: the tooltip stays until the pointer leaves.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get settingsTooltipHideNever;

  /// A tooltip timing choice in seconds, such as 0.3 s.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s'**
  String settingsSeconds(double seconds);

  /// The default tooltip timing choice in seconds, such as 0.7 s · default.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s · default'**
  String settingsSecondsDefault(double seconds);

  /// Settings › General group heading.
  ///
  /// In en, this message translates to:
  /// **'While you scroll'**
  String get settingsWhileScrolling;

  /// Settings › General › While you scroll row.
  ///
  /// In en, this message translates to:
  /// **'Hide controls'**
  String get settingsHideControls;

  /// The Hide controls row's hint.
  ///
  /// In en, this message translates to:
  /// **'Toolbars and panels step aside while you scroll the graph. The minimap stays.'**
  String get settingsHideControlsHint;

  /// VoiceOver name of the Hide controls switch.
  ///
  /// In en, this message translates to:
  /// **'Hide controls while scrolling'**
  String get settingsHideControlsSwitch;

  /// Settings › General group heading.
  ///
  /// In en, this message translates to:
  /// **'Diffs'**
  String get settingsDiffs;

  /// Settings › General › Diffs row.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get settingsDiffLayout;

  /// VoiceOver name of the diff layout choice.
  ///
  /// In en, this message translates to:
  /// **'Diff layout'**
  String get settingsDiffLayoutLabel;

  /// Diff layout choice: one column.
  ///
  /// In en, this message translates to:
  /// **'Unified'**
  String get settingsDiffUnified;

  /// Diff layout choice: two columns.
  ///
  /// In en, this message translates to:
  /// **'Side by side'**
  String get settingsDiffSideBySide;

  /// Settings › General › Diffs row and VoiceOver name of its choice: the font of the code in diffs and the config file.
  ///
  /// In en, this message translates to:
  /// **'Code font'**
  String get settingsCodeFont;

  /// The Code font row's hint.
  ///
  /// In en, this message translates to:
  /// **'The monospaced fonts on this Mac.'**
  String get settingsCodeFontHint;

  /// Code font choice: the font that ships with the app (family is its name, JetBrains Mono).
  ///
  /// In en, this message translates to:
  /// **'{family} · built in'**
  String settingsCodeFontBuiltIn(String family);

  /// Code font choice: the saved font is not on this Mac. Kept short: the choice field is narrow; the row's hint says what draws instead.
  ///
  /// In en, this message translates to:
  /// **'{family} · not installed'**
  String settingsCodeFontMissing(String family);

  /// The Code font row's hint while the saved font is not on this Mac: the code draws in fallback (the built-in font). The setting stays.
  ///
  /// In en, this message translates to:
  /// **'{family} is not installed. The code uses {fallback}.'**
  String settingsCodeFontMissingHint(String family, String fallback);

  /// Settings › General › Diffs row and VoiceOver name of its choice: the size of the code in points.
  ///
  /// In en, this message translates to:
  /// **'Code size'**
  String get settingsCodeSize;

  /// The Code size row's hint.
  ///
  /// In en, this message translates to:
  /// **'Diffs and the config file. Zoom scales it like everything else.'**
  String get settingsCodeSizeHint;

  /// Code size choice in points.
  ///
  /// In en, this message translates to:
  /// **'{size} pt'**
  String settingsCodeSizePoints(int size);

  /// Code size choice: the default size in points.
  ///
  /// In en, this message translates to:
  /// **'{size} pt · default'**
  String settingsCodeSizeDefault(int size);

  /// Settings › General › Diffs row and VoiceOver name of its choice: how every diff treats whitespace (the same setting as the diff options menu).
  ///
  /// In en, this message translates to:
  /// **'Whitespace'**
  String get settingsDiffWhitespace;

  /// Settings › General › Diffs row under Layout: whether one horizontal scroll moves both sides of a side-by-side diff.
  ///
  /// In en, this message translates to:
  /// **'Scroll sides together'**
  String get settingsDiffScrollTogether;

  /// The Scroll sides together row's hint.
  ///
  /// In en, this message translates to:
  /// **'Side by side: one horizontal scroll moves both sides.'**
  String get settingsDiffScrollTogetherHint;

  /// VoiceOver name of the Scroll sides together switch.
  ///
  /// In en, this message translates to:
  /// **'Scroll both sides of a side-by-side diff together'**
  String get settingsDiffScrollTogetherSwitch;

  /// Settings › General › Diffs row: whether the diff marks the words that changed inside a line.
  ///
  /// In en, this message translates to:
  /// **'Changed words'**
  String get settingsDiffWordMarks;

  /// The Changed words row's hint. jj diff is the command's name, lowercase.
  ///
  /// In en, this message translates to:
  /// **'Marks the words that changed inside a line, where jj diff underlines them.'**
  String get settingsDiffWordMarksHint;

  /// VoiceOver name of the Changed words switch.
  ///
  /// In en, this message translates to:
  /// **'Mark changed words'**
  String get settingsDiffWordMarksSwitch;

  /// Settings › General › Diffs row (diff.color-words.max-inline-alternation).
  ///
  /// In en, this message translates to:
  /// **'Inline changes'**
  String get settingsDiffInline;

  /// The Inline changes row's hint.
  ///
  /// In en, this message translates to:
  /// **'How often a line may switch between removed and added words before it shows as an old and a new line. Experimental in jj.'**
  String get settingsDiffInlineHint;

  /// Inline changes choice: 0, every changed line shows as an old and a new line.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get settingsDiffInlineNever;

  /// Inline changes choice: at most count switches inside one line.
  ///
  /// In en, this message translates to:
  /// **'Up to {count}'**
  String settingsDiffInlineUpTo(int count);

  /// Inline changes choice: -1, no limit.
  ///
  /// In en, this message translates to:
  /// **'Always'**
  String get settingsDiffInlineAlways;

  /// Settings › General › Diffs row (diff.color-words.context).
  ///
  /// In en, this message translates to:
  /// **'Context lines'**
  String get settingsDiffContext;

  /// The Context lines row's hint.
  ///
  /// In en, this message translates to:
  /// **'Unchanged lines shown around each part.'**
  String get settingsDiffContextHint;

  /// Story 10.39: Settings › General › Diffs row: the inspector's file list.
  ///
  /// In en, this message translates to:
  /// **'File list'**
  String get settingsDiffFileList;

  /// Story 10.39: File list choice: one row per file.
  ///
  /// In en, this message translates to:
  /// **'Flat'**
  String get settingsDiffFileListFlat;

  /// Story 10.39: File list choice: folders with their files.
  ///
  /// In en, this message translates to:
  /// **'Tree'**
  String get settingsDiffFileListTree;

  /// Story 10.39: Settings › General group heading: the editor Open in Editor starts.
  ///
  /// In en, this message translates to:
  /// **'Editor'**
  String get settingsEditor;

  /// Story 10.39: Settings › General › Editor row choosing the editor.
  ///
  /// In en, this message translates to:
  /// **'Open files in'**
  String get settingsEditorOpenIn;

  /// Story 10.39: Open files in choice: no editor.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get settingsEditorNone;

  /// Story 10.39: Open files in choice of a launcher: the product name and its command.
  ///
  /// In en, this message translates to:
  /// **'{app} — {program}'**
  String settingsEditorLauncher(String app, String program);

  /// Story 10.39: Open files in choice: a command line of the user's own.
  ///
  /// In en, this message translates to:
  /// **'Custom command'**
  String get settingsEditorCustom;

  /// Story 10.39: Settings › General › Editor row: the custom command line.
  ///
  /// In en, this message translates to:
  /// **'Command'**
  String get settingsEditorCommand;

  /// Story 10.39: hint of the Command row; file and line are the literal markers the user types, passed in as text.
  ///
  /// In en, this message translates to:
  /// **'{file} and {line} are replaced; IntelliJ: idea --line {line} {file}'**
  String settingsEditorCommandHint(String file, String line);

  /// Story 10.39: error of the Command row when the command lacks the file marker; file is that literal marker.
  ///
  /// In en, this message translates to:
  /// **'The command must hold {file}.'**
  String settingsEditorCommandNoFile(String file);

  /// Appended to a General jj row's hint when the open project's repo or workspace config sets the key.
  ///
  /// In en, this message translates to:
  /// **'The open project sets its own value.'**
  String get settingsProjectSetsOwn;

  /// A jj row's error line when the config holds a value jj cannot read; value is the raw TOML value.
  ///
  /// In en, this message translates to:
  /// **'jj can’t read {value}.'**
  String settingsJjCantRead(String value);

  /// Settings group heading (General and Project).
  ///
  /// In en, this message translates to:
  /// **'Identity'**
  String get settingsIdentity;

  /// Settings › General › Identity row (user.name).
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get settingsName;

  /// Settings › Identity row (user.email).
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get settingsEmail;

  /// VoiceOver name of the Project tab's email field.
  ///
  /// In en, this message translates to:
  /// **'Project email'**
  String get settingsProjectEmail;

  /// Settings › Project group heading.
  ///
  /// In en, this message translates to:
  /// **'Remotes'**
  String get settingsRemotes;

  /// Settings › Project › Remotes row (git.fetch).
  ///
  /// In en, this message translates to:
  /// **'Fetch from'**
  String get settingsFetchFrom;

  /// Settings › Project › Remotes row (git.push).
  ///
  /// In en, this message translates to:
  /// **'Push to'**
  String get settingsPushTo;

  /// Fetch from / Push to when the repository has no remote.
  ///
  /// In en, this message translates to:
  /// **'No remotes'**
  String get settingsNoRemotes;

  /// Settings › Project › Remotes row: how often the project checks its remotes by itself while Zanshin is in front. Reload checks them whatever it says.
  ///
  /// In en, this message translates to:
  /// **'Check for remote changes automatically'**
  String get settingsRemotePoll;

  /// Check for remote changes automatically: never.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get settingsRemotePollOff;

  /// Check for remote changes automatically: every 5 minutes.
  ///
  /// In en, this message translates to:
  /// **'5 min'**
  String get settingsRemotePoll5;

  /// Check for remote changes automatically: every 15 minutes.
  ///
  /// In en, this message translates to:
  /// **'15 min'**
  String get settingsRemotePoll15;

  /// Fetch from / Push to option naming a remote the repository no longer has.
  ///
  /// In en, this message translates to:
  /// **'{name} — not a remote'**
  String settingsNotARemote(String name);

  /// Settings › Project › Remotes row while the repository has no remote.
  ///
  /// In en, this message translates to:
  /// **'No remotes yet. Fetch and push need one.'**
  String get settingsRemotesEmpty;

  /// A remote row's URL line when the remote has only a push URL.
  ///
  /// In en, this message translates to:
  /// **'No fetch URL'**
  String get settingsRemoteNoFetchUrl;

  /// Lead word of a remote row's second URL line, the push URL.
  ///
  /// In en, this message translates to:
  /// **'push'**
  String get settingsRemotePushLabel;

  /// VoiceOver reading of a remote row: its name and its fetch URL (credentials hidden).
  ///
  /// In en, this message translates to:
  /// **'{name}, {url}'**
  String settingsRemoteRow(String name, String url);

  /// VoiceOver reading of a remote row whose push URL differs from its fetch URL: its name, fetch URL and push URL (credentials hidden).
  ///
  /// In en, this message translates to:
  /// **'{name}, {url}, push {pushUrl}'**
  String settingsRemoteRowPush(String name, String url, String pushUrl);

  /// VoiceOver name of a remote row's ••• button.
  ///
  /// In en, this message translates to:
  /// **'More for {name}'**
  String settingsRemoteMore(String name);

  /// A remote's ••• menu item: rename it in the row.
  ///
  /// In en, this message translates to:
  /// **'Rename…'**
  String get settingsRemoteRenameItem;

  /// A remote's ••• menu item: change its URLs in the row.
  ///
  /// In en, this message translates to:
  /// **'Set URL…'**
  String get settingsRemoteSetUrlItem;

  /// A remote's ••• menu item: remove it (asks first).
  ///
  /// In en, this message translates to:
  /// **'Remove…'**
  String get settingsRemoteRemoveItem;

  /// The Remotes list's last row: opens the add form.
  ///
  /// In en, this message translates to:
  /// **'Add remote…'**
  String get settingsRemoteAdd;

  /// Heading of the add form row.
  ///
  /// In en, this message translates to:
  /// **'Add remote'**
  String get settingsRemoteAddTitle;

  /// Beside the remote's name while its row is the rename form.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get settingsRemoteRenameTitle;

  /// Beside the remote's name while its row is the set-URL form.
  ///
  /// In en, this message translates to:
  /// **'Set URL'**
  String get settingsRemoteSetUrlTitle;

  /// Add form field label: the new remote's name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get settingsRemoteName;

  /// Rename form field label.
  ///
  /// In en, this message translates to:
  /// **'New name'**
  String get settingsRemoteNewName;

  /// Remote form field label: the fetch URL.
  ///
  /// In en, this message translates to:
  /// **'URL'**
  String get settingsRemoteUrl;

  /// Remote form field label: the push URL.
  ///
  /// In en, this message translates to:
  /// **'Push URL'**
  String get settingsRemotePushUrl;

  /// Placeholder of an empty push URL field: the remote pushes to its URL.
  ///
  /// In en, this message translates to:
  /// **'Same as URL'**
  String get settingsRemoteSameAsUrl;

  /// Hint under the add form's push URL field.
  ///
  /// In en, this message translates to:
  /// **'Optional. jj can’t remove a remote with a push URL later — git remote remove can.'**
  String get settingsRemoteAddPushHint;

  /// Hint under the rename form's field; before/after are a bookmark@remote under the old and new name.
  ///
  /// In en, this message translates to:
  /// **'Its remote bookmarks follow: {before} becomes {after}.'**
  String settingsRemoteRenameHint(String before, String after);

  /// Hint under the set-URL form's URL field when the URL carries a credential.
  ///
  /// In en, this message translates to:
  /// **'Holds a credential, so it stays hidden. Type a new URL to replace it.'**
  String get settingsRemoteCredentialHint;

  /// Hint under the set-URL form's push URL field when the remote has its own push URL.
  ///
  /// In en, this message translates to:
  /// **'Empty leaves it as it is: jj can set a push URL, not remove one.'**
  String get settingsRemotePushKeepHint;

  /// A remote form's cancel button.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get settingsRemoteCancel;

  /// The add form's primary button.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get settingsRemoteAddVerb;

  /// The rename form's primary button.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get settingsRemoteRenameVerb;

  /// The set-URL form's primary button.
  ///
  /// In en, this message translates to:
  /// **'Set URL'**
  String get settingsRemoteSetUrlVerb;

  /// Plain sentence after jj's refusal of the reserved remote name git.
  ///
  /// In en, this message translates to:
  /// **'jj uses the name git for the repository on disk. Choose another name.'**
  String get settingsRemoteReservedHelp;

  /// Plain sentence after jj's 'nonstandard configuration' refusal; command is the git command that removes the remote.
  ///
  /// In en, this message translates to:
  /// **'Its git config has entries jj doesn’t manage, such as a push URL, so jj leaves it alone. {command} removes it.'**
  String settingsRemoteNonstandardHelp(String command);

  /// Title of the sheet asking before a remote is removed.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}?'**
  String settingsRemoteRemoveTitle(String name);

  /// Body of the remove-remote sheet; bookmark is an example remote bookmark, undo the jj command.
  ///
  /// In en, this message translates to:
  /// **'Its remote bookmarks ({bookmark} and the rest) leave this repository and git forgets its URLs. Your own bookmarks and changes stay. {undo} can’t bring the URLs back.'**
  String settingsRemoteRemoveBody(String bookmark, String undo);

  /// The remove-remote sheet's destructive button.
  ///
  /// In en, this message translates to:
  /// **'Remove remote'**
  String get settingsRemoteRemoveConfirm;

  /// The scope line's link after the config file's path: opens the Config file page (jj config edit).
  ///
  /// In en, this message translates to:
  /// **'Edit…'**
  String get settingsConfigEdit;

  /// The Config file page's title, and the file's name in the Discard sheet while its path is unknown.
  ///
  /// In en, this message translates to:
  /// **'Config file'**
  String get settingsConfigTitle;

  /// The Config file page's sentence under its title in the General tab (the user config file).
  ///
  /// In en, this message translates to:
  /// **'jj’s settings for every repository on this Mac, as TOML. The rows in General write here too.'**
  String get settingsConfigIntroUser;

  /// The Config file page's sentence under its title in the Project tab (the repo config file); name is shown semibold.
  ///
  /// In en, this message translates to:
  /// **'jj’s settings for {name} only. They win over your user config.'**
  String settingsConfigIntroProject(String name);

  /// The editor's bar while the text differs from the saved file.
  ///
  /// In en, this message translates to:
  /// **'Edited'**
  String get settingsConfigEdited;

  /// The editor's bar for a moment after a save, after a check mark.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get settingsConfigSaved;

  /// Notice under the editor's bar when the file changed on disk while the draft has edits.
  ///
  /// In en, this message translates to:
  /// **'The file changed on disk while you edited it.'**
  String get settingsConfigStale;

  /// The changed-on-disk notice's button: replaces the edits with the file on disk.
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get settingsConfigReload;

  /// VoiceOver name of the config file editor.
  ///
  /// In en, this message translates to:
  /// **'Contents of {path}'**
  String settingsConfigEditorLabel(String path);

  /// Heading of the error under the editor when jj refused the text (no position known).
  ///
  /// In en, this message translates to:
  /// **'Not saved'**
  String get settingsConfigNotSaved;

  /// Heading of the error under the editor when jj refused the text at a position.
  ///
  /// In en, this message translates to:
  /// **'Not saved: line {line}, column {column}'**
  String settingsConfigNotSavedAt(int line, int column);

  /// The sentence after jj's parse error under the editor.
  ///
  /// In en, this message translates to:
  /// **'jj only writes a file it can read back. Fix the marked spot, or Revert to the saved file.'**
  String get settingsConfigHelp;

  /// The parse error's button: puts the caret on the marked spot.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get settingsConfigShow;

  /// The Config file page's footer hint.
  ///
  /// In en, this message translates to:
  /// **'⌘S saves'**
  String get settingsConfigKey;

  /// The Config file page's button: back to the saved file.
  ///
  /// In en, this message translates to:
  /// **'Revert'**
  String get settingsConfigRevert;

  /// The Config file page's primary button (⌘S): writes the file after jj checked it.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get settingsConfigSave;

  /// Title of the sheet asking before the Config file page is left with edits.
  ///
  /// In en, this message translates to:
  /// **'Discard your edits to {file}?'**
  String settingsConfigDiscardTitle(String file);

  /// Body of the discard-edits sheet.
  ///
  /// In en, this message translates to:
  /// **'The file stays as you last saved it.'**
  String get settingsConfigDiscardBody;

  /// The discard-edits sheet's destructive button.
  ///
  /// In en, this message translates to:
  /// **'Discard edits'**
  String get settingsConfigDiscardConfirm;

  /// Settings › Project group heading.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get settingsHistory;

  /// Settings › Project group heading: what Zanshin remembers about the project's view (Story 10.37).
  ///
  /// In en, this message translates to:
  /// **'View state'**
  String get settingsViewState;

  /// Settings › Project › View state row: clears the project's Viewed marks and stack toggles.
  ///
  /// In en, this message translates to:
  /// **'Reset view state'**
  String get settingsResetViewState;

  /// Hint under the Reset view state row: what the reset clears.
  ///
  /// In en, this message translates to:
  /// **'Clears the files marked Viewed and the stacks you expanded or collapsed.'**
  String get settingsResetViewStateHint;

  /// The Reset view state row's button.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get settingsResetViewStateButton;

  /// Settings › Project › History row (the trunk() alias).
  ///
  /// In en, this message translates to:
  /// **'Trunk'**
  String get settingsTrunk;

  /// The Trunk choice while the alias is unset: jj's builtin trunk().
  ///
  /// In en, this message translates to:
  /// **'jj’s default'**
  String get settingsTrunkDefault;

  /// The row and field for a trunk() revset of one's own.
  ///
  /// In en, this message translates to:
  /// **'Custom trunk'**
  String get settingsTrunkCustom;

  /// The Trunk select's last choice: opens a field for one's own revset.
  ///
  /// In en, this message translates to:
  /// **'Custom…'**
  String get settingsTrunkCustomEllipsis;

  /// Settings › Project › Identity row: a user.email of the repository's own.
  ///
  /// In en, this message translates to:
  /// **'Use a different email here'**
  String get settingsOwnEmail;

  /// The Use a different email here row's hint.
  ///
  /// In en, this message translates to:
  /// **'For work repositories with their own address.'**
  String get settingsOwnEmailHint;

  /// VoiceOver name of the Use a different email here switch.
  ///
  /// In en, this message translates to:
  /// **'Use a different email'**
  String get settingsOwnEmailSwitch;

  /// Settings › Project › History row and the page it opens.
  ///
  /// In en, this message translates to:
  /// **'Immutable commits'**
  String get settingsImmutableTitle;

  /// The Immutable commits row's summary while all four built-ins are on.
  ///
  /// In en, this message translates to:
  /// **'jj’s default (trunk, tags, remote bookmarks you don’t track)'**
  String get settingsImmutableSummaryDefault;

  /// Immutable commits summary item.
  ///
  /// In en, this message translates to:
  /// **'trunk'**
  String get settingsImmutableSummaryTrunk;

  /// Immutable commits summary item.
  ///
  /// In en, this message translates to:
  /// **'tags'**
  String get settingsImmutableSummaryTags;

  /// Immutable commits summary item.
  ///
  /// In en, this message translates to:
  /// **'untracked remote bookmarks'**
  String get settingsImmutableSummaryRemoteBookmarks;

  /// Immutable commits summary item.
  ///
  /// In en, this message translates to:
  /// **'untracked remote tags'**
  String get settingsImmutableSummaryRemoteTags;

  /// Immutable commits summary item.
  ///
  /// In en, this message translates to:
  /// **'other people’s changes'**
  String get settingsImmutableSummaryOthers;

  /// Immutable commits summary item.
  ///
  /// In en, this message translates to:
  /// **'a custom revset'**
  String get settingsImmutableSummaryCustom;

  /// Immutable commits summary when nothing is on; root() is jj's revset.
  ///
  /// In en, this message translates to:
  /// **'Only root()'**
  String get settingsImmutableSummaryNone;

  /// The Immutable commits page's sentence under its title.
  ///
  /// In en, this message translates to:
  /// **'jj won’t rewrite these commits or anything below them: no edit, describe, squash, rebase or abandon. New change on top and Revert still work. In the graph they’re hatched.'**
  String get settingsImmutableIntro;

  /// Immutable commits group heading.
  ///
  /// In en, this message translates to:
  /// **'Built in'**
  String get settingsImmutableBuiltIn;

  /// Immutable commits switch row: trunk().
  ///
  /// In en, this message translates to:
  /// **'Trunk'**
  String get settingsImmutableTrunk;

  /// The Trunk switch's hint; trunk() is jj's revset, trunk its current value.
  ///
  /// In en, this message translates to:
  /// **'Your main line. trunk() is {trunk}, set under History.'**
  String settingsImmutableTrunkHint(String trunk);

  /// Immutable commits switch row: tags().
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get settingsImmutableTags;

  /// The Tags switch's hint.
  ///
  /// In en, this message translates to:
  /// **'Released versions.'**
  String get settingsImmutableTagsHint;

  /// Immutable commits switch row: untracked_remote_bookmarks().
  ///
  /// In en, this message translates to:
  /// **'Remote bookmarks you don’t track'**
  String get settingsImmutableRemoteBookmarks;

  /// The remote bookmarks switch's hint.
  ///
  /// In en, this message translates to:
  /// **'Fetched, but not yours to rewrite.'**
  String get settingsImmutableRemoteBookmarksHint;

  /// Immutable commits switch row: untracked_remote_tags().
  ///
  /// In en, this message translates to:
  /// **'Remote tags you don’t track'**
  String get settingsImmutableRemoteTags;

  /// The remote tags switch's hint.
  ///
  /// In en, this message translates to:
  /// **'Fetched, but not yours to move.'**
  String get settingsImmutableRemoteTagsHint;

  /// The Tags switch's hint naming this repository's tags (or settingsImmutableNoneHere).
  ///
  /// In en, this message translates to:
  /// **'Released versions: {names}.'**
  String settingsImmutableTagsNamed(String names);

  /// Tooltip and VoiceOver hint of a bookmark chip on the Immutable commits page whose name a local tag also has: jj resolves the chip's present(…) term to the tag.
  ///
  /// In en, this message translates to:
  /// **'A tag is named {name} too. jj reads present({symbol}) as the tag.'**
  String settingsImmutableChipTag(String name, String symbol);

  /// The remote bookmarks switch's hint naming this repository's untracked remote bookmarks (or settingsImmutableNoneHere).
  ///
  /// In en, this message translates to:
  /// **'Fetched, but not yours to rewrite: {names}.'**
  String settingsImmutableRemoteBookmarksNamed(String names);

  /// The remote tags switch's hint naming this repository's untracked remote tags.
  ///
  /// In en, this message translates to:
  /// **'Fetched, but not yours to move: {names}.'**
  String settingsImmutableRemoteTagsNamed(String names);

  /// The remote tags switch's hint when this repository has no untracked remote tags.
  ///
  /// In en, this message translates to:
  /// **'None in this repository.'**
  String get settingsImmutableRemoteTagsNone;

  /// Stands in a hint's name list when this repository has no match.
  ///
  /// In en, this message translates to:
  /// **'none here'**
  String get settingsImmutableNoneHere;

  /// The last item of a shortened name list: how many names it leaves out.
  ///
  /// In en, this message translates to:
  /// **'{count} more'**
  String settingsImmutableMore(int count);

  /// Immutable commits group heading.
  ///
  /// In en, this message translates to:
  /// **'Also immutable'**
  String get settingsImmutableAlso;

  /// Immutable commits switch row: everything after trunk() that is not yours.
  ///
  /// In en, this message translates to:
  /// **'Other people’s changes'**
  String get settingsImmutableOthers;

  /// The Other people's changes switch's hint.
  ///
  /// In en, this message translates to:
  /// **'Everything after trunk() that isn’t yours. What’s below them is locked too, your own changes included.'**
  String get settingsImmutableOthersHint;

  /// Immutable commits row: bookmark chips.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get settingsImmutableBookmarks;

  /// The Bookmarks row's hint.
  ///
  /// In en, this message translates to:
  /// **'A release or shared bookmark you never rewrite.'**
  String get settingsImmutableBookmarksHint;

  /// The add chip that opens a menu of the other bookmarks.
  ///
  /// In en, this message translates to:
  /// **'Bookmark…'**
  String get settingsImmutableAddBookmark;

  /// Immutable commits row: a revset of one's own.
  ///
  /// In en, this message translates to:
  /// **'Custom revset'**
  String get settingsImmutableCustom;

  /// The Custom revset row's hint.
  ///
  /// In en, this message translates to:
  /// **'Joined with |. Written once jj resolves it.'**
  String get settingsImmutableCustomHint;

  /// Immutable commits group heading over the TOML as written.
  ///
  /// In en, this message translates to:
  /// **'Result'**
  String get settingsImmutableResult;

  /// After the bold count of immutable commits.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{commit is immutable} other{commits are immutable}}'**
  String settingsImmutableCountSuffix(int count);

  /// The note under the result; root is jj's root() revset, flag jj's --ignore-immutable.
  ///
  /// In en, this message translates to:
  /// **'{root} is always immutable. To rewrite one anyway, jj needs {flag}.'**
  String settingsImmutableRootNote(String root, String flag);

  /// Unsets the repository's immutable_heads() alias.
  ///
  /// In en, this message translates to:
  /// **'Reset to jj’s default'**
  String get settingsImmutableReset;

  /// Fetch button tooltip above the jj command (jj git fetch): what a fetch does; remotes are the default fetch remotes, comma-separated.
  ///
  /// In en, this message translates to:
  /// **'Downloads new commits and bookmarks from {remotes}; your own changes stay as they are.'**
  String syncFetchTooltip(String remotes);

  /// Fetch button tooltip above the jj command (jj git fetch) while there is no default fetch remote to name.
  ///
  /// In en, this message translates to:
  /// **'Downloads new commits and bookmarks; your own changes stay as they are.'**
  String get syncFetchTooltipNoName;

  /// Fetch button tooltip line per remote while the poll found changed bookmarks.
  ///
  /// In en, this message translates to:
  /// **'{names} changed on {remote}'**
  String syncFetchChanged(String names, String remote);

  /// Fetch button tooltip while a fetch runs without progress yet.
  ///
  /// In en, this message translates to:
  /// **'Fetching…'**
  String get syncFetching;

  /// Fetch button tooltip while a fetch runs.
  ///
  /// In en, this message translates to:
  /// **'Fetching… {percent}%'**
  String syncFetchingPercent(int percent);

  /// Second line of the Fetch or Push button's tooltip while its fetch or push runs.
  ///
  /// In en, this message translates to:
  /// **'Click to stop.'**
  String get syncClickToStop;

  /// Push button tooltip while a push without the Push window runs (deleting a ref on the remote).
  ///
  /// In en, this message translates to:
  /// **'Pushing…'**
  String get syncPushing;

  /// VoiceOver name of the Fetch button while a fetch runs: a press stops it.
  ///
  /// In en, this message translates to:
  /// **'Stop the fetch'**
  String get syncFetchStop;

  /// Toast after the user stopped a fetch.
  ///
  /// In en, this message translates to:
  /// **'Fetch stopped'**
  String get syncFetchStopped;

  /// Push button tooltip above the jj command; remotes are the default push remotes.
  ///
  /// In en, this message translates to:
  /// **'Choose what to push to {remotes}'**
  String syncPushTooltip(String remotes);

  /// Push button tooltip above the jj command while there is no default push remote to name.
  ///
  /// In en, this message translates to:
  /// **'Choose what to push'**
  String get syncPushTooltipNoName;

  /// Why Fetch or Push is disabled: the repository has no Git remote.
  ///
  /// In en, this message translates to:
  /// **'No remote'**
  String get syncNoRemote;

  /// Why Fetch is disabled: the repository has remotes, but none that jj git fetch uses without being told.
  ///
  /// In en, this message translates to:
  /// **'No default remote to fetch from'**
  String get syncNoDefaultRemote;

  /// Why Fetch or Push is disabled, and in place of the remotes in Settings › Project: jj refused to read them.
  ///
  /// In en, this message translates to:
  /// **'The remotes could not be read'**
  String get remotesUnreadable;

  /// Tooltip of the top bar's Reload button while Reload waits for the remotes.
  ///
  /// In en, this message translates to:
  /// **'Asking the remotes what changed there. Click to stop.'**
  String get syncReloadWaiting;

  /// VoiceOver name of the Reload button while Reload waits for the remotes: a press stops it.
  ///
  /// In en, this message translates to:
  /// **'Stop checking the remotes'**
  String get syncReloadStop;

  /// Part of the toast after Reload when the check of the remotes was stopped; what was found before stands before it.
  ///
  /// In en, this message translates to:
  /// **'Stopped checking the remotes'**
  String get syncReloadStopped;

  /// Part of the toast after Reload, per remote: how many of its bookmarks differ from what was fetched last.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 bookmark} other{{count} bookmarks}} changed on {remote}'**
  String syncReloadBookmarksChanged(int count, String remote);

  /// Part of the toast after Reload, per remote: how many of its tags differ from what was fetched last.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 tag} other{{count} tags}} changed on {remote}'**
  String syncReloadTagsChanged(int count, String remote);

  /// Part of the toast after Reload, per remote: how many of its bookmarks and tags differ from what was fetched last.
  ///
  /// In en, this message translates to:
  /// **'{bookmarks, plural, =1{1 bookmark} other{{bookmarks} bookmarks}} and {tags, plural, =1{1 tag} other{{tags} tags}} changed on {remote}'**
  String syncReloadBookmarksAndTagsChanged(int bookmarks, int tags, String remote);

  /// Part of the warning toast after Reload, per remote that did not answer or refused; reason is git's text, verbatim, perhaps of several lines.
  ///
  /// In en, this message translates to:
  /// **'Could not check {remote}: {reason}'**
  String syncReloadCheckFailed(String remote, String reason);

  /// Toast after Reload when the graph's operation and the list of remotes did not change and every asked remote answered without a change.
  ///
  /// In en, this message translates to:
  /// **'Up to date'**
  String get syncReloadUpToDate;

  /// Toast after Reload, or its first part, when the graph moved to a new operation and the list of remotes did not change.
  ///
  /// In en, this message translates to:
  /// **'The graph is at a new operation'**
  String get syncReloadNewOperation;

  /// Toast after Reload, or its first part, when the list of remotes (names or default fetch/push remotes) changed and the graph's operation did not.
  ///
  /// In en, this message translates to:
  /// **'The remotes changed'**
  String get syncReloadRemotesChanged;

  /// Toast after Reload, or its first part, when both the graph's operation and the list of remotes changed.
  ///
  /// In en, this message translates to:
  /// **'The graph is at a new operation and the remotes changed'**
  String get syncReloadBoth;

  /// Warning toast after Reload when reading the project's state (its status line, bookmark) failed; the last state stays.
  ///
  /// In en, this message translates to:
  /// **'Reload could not read the project’s state'**
  String get syncReloadReadFailedProject;

  /// Warning toast after Reload when reading the remotes (names or default fetch/push remotes) failed.
  ///
  /// In en, this message translates to:
  /// **'Reload could not read the remotes'**
  String get syncReloadReadFailedRemotes;

  /// Warning toast after Reload when both the project read and the remote reads failed.
  ///
  /// In en, this message translates to:
  /// **'Reload could not read the project’s state or the remotes'**
  String get syncReloadReadFailedBoth;

  /// Toast after a fetch; count is the number of remote bookmarks it changed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Fetched from {remotes}} =1{Fetched from {remotes} · 1 bookmark changed} other{Fetched from {remotes} · {count} bookmarks changed}}'**
  String toastFetched(int count, String remotes);

  /// Toast after a push; names are the pushed bookmarks and tags, remotes where they went. toastPushedMore follows it for those that went to other remotes.
  ///
  /// In en, this message translates to:
  /// **'Pushed {names} to {remotes}'**
  String toastPushed(String names, String remotes);

  /// Continues toastPushed (Pushed main to origin, upstream; beta to origin) with the bookmarks and tags that went to other remotes; more than one can follow.
  ///
  /// In en, this message translates to:
  /// **'; {names} to {remotes}'**
  String toastPushedMore(String names, String remotes);

  /// Toast after a push: sums up at least three refs it skipped because remote has none of that name yet; kind is tag or bookmark. Follows jj's words for one of them.
  ///
  /// In en, this message translates to:
  /// **'Refusing to create {count} new remote {kind, select, tag{tags} other{bookmarks}} on {remote}'**
  String toastPushSkippedNew(int count, String kind, String remote);

  /// Toast after a push: sums up at least three refs it skipped because remote has one of that name that is not tracked; kind is tag or bookmark. Follows jj's words for one of them.
  ///
  /// In en, this message translates to:
  /// **'{count} non-tracking remote {kind, select, tag{tags} other{bookmarks}} exist on {remote}'**
  String toastPushSkippedUntracked(int count, String kind, String remote);

  /// Toast after a push: sums up at least three refs it skipped because the local one is conflicted; kind is tag or bookmark. Follows jj's words for one of them.
  ///
  /// In en, this message translates to:
  /// **'{count} {kind, select, tag{tags} other{bookmarks}} are conflicted'**
  String toastPushSkippedConflicted(int count, String kind);

  /// Toast after a push: sums up at least three refs it skipped because the one on remote is conflicted; kind is tag or bookmark. Follows jj's words for one of them.
  ///
  /// In en, this message translates to:
  /// **'{count} {kind, select, tag{tags} other{bookmarks}} are conflicted on {remote}'**
  String toastPushSkippedRemoteConflicted(int count, String kind, String remote);

  /// Toast after a push: sums up at least three refs it skipped because they were deleted locally; kind is tag or bookmark. Follows jj's words for one of them.
  ///
  /// In en, this message translates to:
  /// **'Refusing to push {count} deleted {kind, select, tag{tags} other{bookmarks}}'**
  String toastPushSkippedDeleted(int count, String kind);

  /// Toast after a push: sums up at least three refs it skipped because a commit of each is not ready for the same reasons; kind is tag or bookmark, reasons are the toastPushReason… texts, joined with toastListAnd. Follows jj's words for one of them.
  ///
  /// In en, this message translates to:
  /// **'Won\'t push {count} {kind, select, tag{tags} other{bookmarks}} with a commit that {reasons}'**
  String toastPushSkippedNotReady(int count, String kind, String reasons);

  /// A reason in toastPushSkippedNotReady, in jj's words: the commit has no description.
  ///
  /// In en, this message translates to:
  /// **'has no description'**
  String get toastPushReasonNoDescription;

  /// A reason in toastPushSkippedNotReady, in jj's words: the name or email of the commit's author or committer is missing.
  ///
  /// In en, this message translates to:
  /// **'has no author and/or committer set'**
  String get toastPushReasonNoAuthor;

  /// A reason in toastPushSkippedNotReady, in jj's words: the commit has conflicts.
  ///
  /// In en, this message translates to:
  /// **'has conflicts'**
  String get toastPushReasonConflicts;

  /// A reason in toastPushSkippedNotReady, in jj's words: git.private-commits names the commit.
  ///
  /// In en, this message translates to:
  /// **'is private'**
  String get toastPushReasonPrivate;

  /// The Push sheet's title and VoiceOver name.
  ///
  /// In en, this message translates to:
  /// **'Push'**
  String get pushSheetTitle;

  /// Before the Push sheet's remote chips: push to these remotes.
  ///
  /// In en, this message translates to:
  /// **'to'**
  String get pushSheetTo;

  /// The Push sheet's list heading without tags; shown as written, in capitals.
  ///
  /// In en, this message translates to:
  /// **'BOOKMARKS'**
  String get pushSheetBookmarks;

  /// The Push sheet's list heading when it lists tags; shown as written, in capitals.
  ///
  /// In en, this message translates to:
  /// **'BOOKMARKS AND TAGS'**
  String get pushSheetBookmarksAndTags;

  /// Bulk choice: what jj git push alone sends.
  ///
  /// In en, this message translates to:
  /// **'As jj git push'**
  String get pushSheetBare;

  /// Tooltip of the As-jj-git-push choice with the default revsets.git-push; kinds is 'tag' while the sheet lists tags; remotes are the chosen remotes joined by ' / '.
  ///
  /// In en, this message translates to:
  /// **'What jj git push sends without options: the {kinds, select, tag{bookmarks and tags} other{bookmarks}} you track, on the commits between {remotes} and @.'**
  String pushSheetBareTooltip(String kinds, String remotes);

  /// Tooltip of the As-jj-git-push choice with a configured revsets.git-push; kinds is 'tag' while the sheet lists tags.
  ///
  /// In en, this message translates to:
  /// **'What jj git push sends without options: the {kinds, select, tag{bookmarks and tags} other{bookmarks}} you track, on the commits in {revset}.'**
  String pushSheetBareTooltipRevset(String kinds, String revset);

  /// Bulk choice: --tracked.
  ///
  /// In en, this message translates to:
  /// **'Tracked'**
  String get pushSheetTracked;

  /// Tooltip of the Tracked choice (--tracked); kinds is 'tag' while the sheet lists tags.
  ///
  /// In en, this message translates to:
  /// **'Every {kinds, select, tag{bookmark or tag} other{bookmark}} you track that has something to send, except the ones you deleted here — also those outside @’s history.'**
  String pushSheetTrackedTooltip(String kinds);

  /// Bulk choice: --all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get pushSheetAll;

  /// Tooltip of the All choice (--all); kinds is 'tag' while the sheet lists tags.
  ///
  /// In en, this message translates to:
  /// **'Every {kinds, select, tag{bookmark or tag} other{bookmark}} that has something to send, except the ones you deleted here — new ones too, jj tracks them.'**
  String pushSheetAllTooltip(String kinds);

  /// Bulk choice: --deleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get pushSheetDeleted;

  /// Tooltip of the Deleted choice (--deleted); kinds is 'tag' while the sheet lists tags; remotes are the chosen remotes joined by ' / '.
  ///
  /// In en, this message translates to:
  /// **'Deletes on {remotes} the {kinds, select, tag{bookmarks and tags} other{bookmarks}} you deleted here (only the ones you track).'**
  String pushSheetDeletedTooltip(String kinds, String remotes);

  /// The Push sheet with nothing to send and no change row; kinds is 'tag' while the sheet lists tags.
  ///
  /// In en, this message translates to:
  /// **'Nothing to push. Pick a {kinds, select, tag{bookmark or tag} other{bookmark}}.'**
  String pushSheetNothingToPush(String kinds);

  /// The Push sheet with nothing to send and a change row; kinds is 'tag' while the sheet lists tags; rev is @ or a change id.
  ///
  /// In en, this message translates to:
  /// **'Nothing to push. Pick a {kinds, select, tag{bookmark or tag} other{bookmark}}, or push {rev} as a new one.'**
  String pushSheetNothingToPushOrChange(String kinds, String rev);

  /// A remote's line for a ref whose untracked remote counterpart is ahead of it.
  ///
  /// In en, this message translates to:
  /// **'behind'**
  String get pushSheetBehind;

  /// A remote's line for a ref whose untracked remote counterpart diverged from it.
  ///
  /// In en, this message translates to:
  /// **'diverged'**
  String get pushSheetDiverged;

  /// Note under a row whose untracked remote counterpart descends from the local one.
  ///
  /// In en, this message translates to:
  /// **'{remote}’s {name} is ahead of yours — there is nothing to push.'**
  String pushUntrackedRemoteAhead(String remote, String name);

  /// Note under a row whose untracked remote counterpart diverged from the local one.
  ///
  /// In en, this message translates to:
  /// **'{remote} already has a different {name}.'**
  String pushUntrackedDiverged(String remote, String name);

  /// Action chip that tracks the untracked remote bookmark or tag of the row's name.
  ///
  /// In en, this message translates to:
  /// **'Bring it in'**
  String get pushFixBringIn;

  /// Tooltip of Bring it in when the remote's ref is ahead of the local one.
  ///
  /// In en, this message translates to:
  /// **'Moves your {name} forward to {remote}’s.'**
  String pushFixBringInAheadTooltip(String name, String remote);

  /// Tooltip of Bring it in when the remote's ref diverged from the local one.
  ///
  /// In en, this message translates to:
  /// **'Your {name} then holds both, as a conflict you resolve in the graph.'**
  String pushFixBringInDivergedTooltip(String name);

  /// Action chip that opens the name popover to rename the local bookmark.
  ///
  /// In en, this message translates to:
  /// **'Rename mine…'**
  String get pushFixRename;

  /// Tooltip of the Rename mine… chip.
  ///
  /// In en, this message translates to:
  /// **'Pushes yours under another name.'**
  String get pushFixRenameTooltip;

  /// Marks a tag row in the Push sheet.
  ///
  /// In en, this message translates to:
  /// **'TAG'**
  String get pushSheetTag;

  /// A bookmark's or tag's line in the Push window when the remote does not have it yet. The commit is its change id and its commit id.
  ///
  /// In en, this message translates to:
  /// **'new on {remote}, at {commit}'**
  String pushSheetNew(String remote, String commit);

  /// pushSheetNew with several remotes: the remote's name stands before the line.
  ///
  /// In en, this message translates to:
  /// **'new, at {commit}'**
  String pushSheetNewThere(String commit);

  /// A bookmark's or tag's line in the Push window when the push deletes it on the remote. The commit is the change id and the commit id the remote has.
  ///
  /// In en, this message translates to:
  /// **'delete on {remote}, was at {commit}'**
  String pushSheetDelete(String remote, String commit);

  /// pushSheetDelete with several remotes: the remote's name stands before the line.
  ///
  /// In en, this message translates to:
  /// **'delete, was at {commit}'**
  String pushSheetDeleteThere(String commit);

  /// A ref's line for a remote it does not go to.
  ///
  /// In en, this message translates to:
  /// **'not sent'**
  String get pushSheetNotSent;

  /// A ref that cannot be named by hand; jj's reason follows.
  ///
  /// In en, this message translates to:
  /// **'refused'**
  String get pushSheetRefused;

  /// Under a commit jj would refuse, once its reasons are allowed.
  ///
  /// In en, this message translates to:
  /// **'Allowed · pushed with {flags}'**
  String pushSheetAllowedWith(String flags);

  /// The short inline chip that allows the one reason jj refuses a commit for.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get pushSheetAllow;

  /// Chip for --allow-empty-description.
  ///
  /// In en, this message translates to:
  /// **'Allow empty descriptions'**
  String get pushSheetAllowEmptyDescription;

  /// Chip for --allow-private.
  ///
  /// In en, this message translates to:
  /// **'Allow private commits'**
  String get pushSheetAllowPrivate;

  /// Chip for --allow-conflicts.
  ///
  /// In en, this message translates to:
  /// **'Allow conflicts'**
  String get pushSheetAllowConflicts;

  /// The change row's label; id is @ or a change id.
  ///
  /// In en, this message translates to:
  /// **'Push {id} as a new bookmark'**
  String pushSheetChange(String id);

  /// VoiceOver name of the change row's name field.
  ///
  /// In en, this message translates to:
  /// **'Bookmark name'**
  String get pushSheetChangeName;

  /// Under the change row's name field while it holds jj's name.
  ///
  /// In en, this message translates to:
  /// **'The name jj generates (templates.git_push_bookmark) — type your own to name it.'**
  String get pushSheetChangeGenerated;

  /// Under the change row's name field once the user typed a name.
  ///
  /// In en, this message translates to:
  /// **'Your name — pushed with --named.'**
  String get pushSheetChangeNamed;

  /// Warning when one of several chosen remotes gets nothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing goes to {remotes}. jj still runs git push there, which fails, and then the push is not recorded.'**
  String pushSheetEmptyRemotes(String remotes);

  /// pushSheetEmptyRemotes with several jj git push in a row: another one can send something there.
  ///
  /// In en, this message translates to:
  /// **'One of the pushes sends nothing to {remotes}. jj still runs git push there, which fails, and then that push is not recorded.'**
  String pushSheetEmptyPush(String remotes);

  /// Note while revsets.git-sign-on-push is not none(), before the dry run tells what the push signs.
  ///
  /// In en, this message translates to:
  /// **'revsets.git-sign-on-push names commits to sign: the push signs the mutable commits it sends that the revset names and rebases their descendants, so the pushed commit IDs can differ from this preview; immutable commits go out unsigned.'**
  String get pushSheetSigning;

  /// Story 11.30: note while revsets.git-sign-on-push is not none(), once the dry run tells how many commits the push signs.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Signs nothing: revsets.git-sign-on-push names no mutable commit to push.} =1{Signs 1 commit: revsets.git-sign-on-push names it, so the push signs it and rebases its descendants, and the pushed commit IDs can differ from this preview.} other{Signs {count} commits: revsets.git-sign-on-push names them, so the push signs them and rebases their descendants, and the pushed commit IDs can differ from this preview.}}'**
  String pushSheetSigningPlan(int count);

  /// Story 11.30: warning above the list of commits revsets.git-sign-on-push names that the push skips because they are immutable.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 commit stays unsigned because it is immutable: the push signs only mutable commits of revsets.git-sign-on-push, and a tag or trunk() makes a commit and its ancestors immutable.} other{{count} commits stay unsigned because they are immutable: the push signs only mutable commits of revsets.git-sign-on-push, and a tag or trunk() makes a commit and its ancestors immutable.}}'**
  String pushSheetSigningSkipped(int count);

  /// Story 11.30: the last line of the skipped-commits list when it shows only the first ones.
  ///
  /// In en, this message translates to:
  /// **'and {count} more'**
  String pushSheetSigningMore(int count);

  /// Footer: the command was checked by a dry run.
  ///
  /// In en, this message translates to:
  /// **'Checked with --dry-run'**
  String get pushSheetChecked;

  /// Footer while the dry run of the command runs.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get pushSheetChecking;

  /// Footer after the push ran.
  ///
  /// In en, this message translates to:
  /// **'Ran'**
  String get pushSheetRan;

  /// VoiceOver name of the footer's command.
  ///
  /// In en, this message translates to:
  /// **'Command'**
  String get pushSheetCommand;

  /// Closes the Push sheet without pushing.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get pushSheetCancel;

  /// The Push window's Cancel button while the push runs: a press stops the push.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get pushSheetStop;

  /// VoiceOver name of the Push window's Stop button, and of the island's Push button while a push without the window runs: a press stops the push.
  ///
  /// In en, this message translates to:
  /// **'Stop the push'**
  String get pushStopName;

  /// The Push window's note and the toast after the user stopped a push that git had run for; remotes are the remotes it reached, joined as a list (a, b and c), and count is how many they are.
  ///
  /// In en, this message translates to:
  /// **'Push stopped. {remotes} may already have taken some bookmarks or tags; jj recorded none of them. A Fetch shows what {remotes} {count, plural, =1{has} other{have}}.'**
  String pushStopped(String remotes, int count);

  /// The Push window's note and the toast after the user stopped a push before git ran for any remote.
  ///
  /// In en, this message translates to:
  /// **'Push stopped. Nothing was sent.'**
  String get pushStoppedNothing;

  /// pushStopped when the Push window runs several jj git push in a row and an earlier one went through before the stopped one.
  ///
  /// In en, this message translates to:
  /// **'Push stopped. {remotes} may already have taken more bookmarks or tags; jj recorded none of those. A Fetch shows what {remotes} {count, plural, =1{has} other{have}}.'**
  String pushStoppedLater(String remotes, int count);

  /// pushStoppedNothing when an earlier jj git push of the same click went through.
  ///
  /// In en, this message translates to:
  /// **'Push stopped. Nothing more was sent.'**
  String get pushStoppedLaterNothing;

  /// Why the Push window's push sent nothing: another program changed the remotes jj pushes to by default. Two lines in the leave sheet once a push it waited for failed; shown inside toastPushFailed too.
  ///
  /// In en, this message translates to:
  /// **'jj’s default push remotes changed, so nothing was pushed.\nThe Push window shows the new ones.'**
  String get pushRemotesChanged;

  /// Title of the sheet that asks, before the project window or the Projects window closes, the app switches to another project, the Projects window opens a project or the app quits, whether to wait for the running push, fetch, clone or creation or stop it. kind is close, switchProject, open or quit; operation is push, fetch, clone or creation while count is 1; count is how many run.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, close{Close} switchProject{Switch} open{Open} other{Quit}} while {count, plural, =1{{operation, select, push{the push runs} fetch{the fetch runs} clone{the clone runs} other{the project is created}}} other{{count} actions run}}?'**
  String leaveTitle(String kind, String operation, int count);

  /// Title of the leave sheet once a push, fetch, clone or creation it waited for failed. kind is close, switchProject, open or quit; operation is push, fetch, clone or creation while count is 1; count is how many failed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{operation, select, push{The push failed.} fetch{The fetch failed.} clone{The clone failed.} other{Creating the project failed.}}} other{{count} actions failed.}} {kind, select, close{Close} switchProject{Switch} open{Open} other{Quit}} anyway?'**
  String leaveFailedTitle(String kind, String operation, int count);

  /// The leave sheet's line for a running push; remotes are its remotes joined as a list (a, b and c), count is how many they are.
  ///
  /// In en, this message translates to:
  /// **'Pushing to {remotes}. A stopped push may already have reached {count, plural, =1{it} other{them}}.'**
  String leavePushing(String remotes, int count);

  /// The leave sheet's line for a running fetch; remotes are its remotes joined as a list (a, b and c).
  ///
  /// In en, this message translates to:
  /// **'Fetching from {remotes}.'**
  String leaveFetching(String remotes);

  /// The leave sheet's line over its progress bar after Wait: operation is push or fetch and remotes its remotes joined as a list while count is 1; count is how many run.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{operation, select, push{Waiting for the push to {remotes}…} other{Waiting for the fetch from {remotes}…}}} other{Waiting for {count} actions…}}'**
  String leaveWaiting(String operation, String remotes, int count);

  /// The leave sheet's line over its progress bar after Wait, while it waits for one clone or creation: operation is clone or creation, folder the folder it clones or creates into.
  ///
  /// In en, this message translates to:
  /// **'{operation, select, clone{Waiting for the clone into {folder}…} other{Waiting for {folder} to be created…}}'**
  String leaveWaitingWork(String operation, String folder);

  /// VoiceOver name of the leave sheet's progress bar while it waits for the push, fetch, clone or creation.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get leaveProgress;

  /// The leave sheet's line below git's reason when the failed push or fetch left nothing in the operation log.
  ///
  /// In en, this message translates to:
  /// **'jj recorded nothing.'**
  String get leaveNothingRecorded;

  /// The leave sheet's button that keeps the project, the Projects window and the app open while the push, fetch, clone or creation runs on; before an open from the Projects window, nothing opens.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get leaveCancel;

  /// The leave sheet's button that stops the push, fetch or clone, then closes the project or the Projects window, switches, opens the project chosen in the Projects window or quits. kind is close, switchProject, open or quit.
  ///
  /// In en, this message translates to:
  /// **'Stop and {kind, select, close{Close} switchProject{Switch} open{Open} other{Quit}}'**
  String leaveStop(String kind);

  /// The leave sheet's default button: waits for the push, fetch, clone or creation, then closes the project or the Projects window, switches, opens the project chosen in the Projects window or quits. kind is close, switchProject, open or quit.
  ///
  /// In en, this message translates to:
  /// **'Wait and {kind, select, close{Close} switchProject{Switch} open{Open} other{Quit}}'**
  String leaveWait(String kind);

  /// The failed leave sheet's default button: keeps the project, the Projects window and the app open; before an open from the Projects window, nothing opens.
  ///
  /// In en, this message translates to:
  /// **'Keep Open'**
  String get leaveKeepOpen;

  /// The failed leave sheet's button that runs the failed push, fetch, clone or creation again and waits for it.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get leaveRetry;

  /// The failed leave sheet's button that closes the project or the Projects window, switches, opens the project chosen in the Projects window or quits although the push, fetch, clone or creation failed. kind is close, switchProject, open or quit.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, close{Close} switchProject{Switch} open{Open} other{Quit}} Anyway'**
  String leaveAnyway(String kind);

  /// Runs the push the footer shows.
  ///
  /// In en, this message translates to:
  /// **'Push'**
  String get pushSheetPush;

  /// Pushes what was not pushed, after one of several jj git push of the Push window failed or was stopped.
  ///
  /// In en, this message translates to:
  /// **'Push again'**
  String get pushSheetAgain;

  /// Beside the small checkbox of a Push row's line while it is off: the push does not create the bookmark or tag on that line's remote.
  ///
  /// In en, this message translates to:
  /// **'will not be pushed'**
  String get pushSheetNotCreated;

  /// Beside the small checkbox of a Push row's line while it is on; kind is tag or bookmark.
  ///
  /// In en, this message translates to:
  /// **'will create a new {kind, select, tag{tag} other{bookmark}}'**
  String pushSheetCreated(String kind);

  /// VoiceOver name of the small checkbox of a Push row's line; text is pushSheetNotCreated or pushSheetCreated.
  ///
  /// In en, this message translates to:
  /// **'{name} on {remote}, {text}'**
  String pushSheetCreateLabel(String name, String remote, String text);

  /// Why the Push window's Push button is off while a fetch runs.
  ///
  /// In en, this message translates to:
  /// **'Waits for the fetch to finish; the preview then reads again.'**
  String get pushSheetWaitFetch;

  /// Closes the Push sheet after a push that failed in part.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get pushSheetDone;

  /// Footer while the push runs.
  ///
  /// In en, this message translates to:
  /// **'Pushing to {remotes}…'**
  String pushSheetPushing(String remotes);

  /// VoiceOver name of the push's progress bar.
  ///
  /// In en, this message translates to:
  /// **'Pushing'**
  String get pushSheetProgress;

  /// After a push that failed in part but wrote its operation.
  ///
  /// In en, this message translates to:
  /// **'The push is recorded, so Undo works as usual.'**
  String get pushSheetRecorded;

  /// After a push that wrote no operation.
  ///
  /// In en, this message translates to:
  /// **'Nothing was recorded.'**
  String get pushSheetNotRecorded;

  /// After several jj git push in a row of which jj recorded only the first ones.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Only the first push is recorded.} other{Only the first {count} pushes are recorded.}}'**
  String pushSheetOnlyFirstRecorded(int count);

  /// A push error at the first remote of a jj git push, after an earlier one of the same click went through.
  ///
  /// In en, this message translates to:
  /// **'The push stopped at {remote}.'**
  String pushSheetStoppedAtLater(String remote);

  /// A push error at one remote after earlier remotes were pushed; earlier are those remotes joined as a list (a, b and c), and count is how many they are.
  ///
  /// In en, this message translates to:
  /// **'The push stopped at {remote}. The {count, plural, =1{push to {earlier} is} other{pushes to {earlier} are}} done.'**
  String pushSheetStoppedAt(String remote, String earlier, int count);

  /// A push error at the first remote.
  ///
  /// In en, this message translates to:
  /// **'The push stopped at {remote}. Nothing was pushed.'**
  String pushSheetStoppedAtFirst(String remote);

  /// A ref's result: pushed.
  ///
  /// In en, this message translates to:
  /// **'pushed'**
  String get pushSheetPushed;

  /// A ref's result: the remote moved it since the last fetch (the lease failed).
  ///
  /// In en, this message translates to:
  /// **'moved on {remote}'**
  String pushSheetMovedOn(String remote);

  /// A ref's result: the remote rejected the update.
  ///
  /// In en, this message translates to:
  /// **'rejected'**
  String get pushSheetRejected;

  /// A ref's result: the push did not reach it.
  ///
  /// In en, this message translates to:
  /// **'not pushed'**
  String get pushSheetNotReached;

  /// Story 11.22: plain explanation under jj's refusal of a conflicted local bookmark or tag.
  ///
  /// In en, this message translates to:
  /// **'Your {name} points at more than one commit — like a branch that moved two ways. Point it at one commit first.'**
  String pushHelpLocalConflicted(String name);

  /// Plain explanation of a conflicted remote bookmark or tag in the Push sheet: under jj's refusal when it is tracked, alone when it is not, as jj's hint to track it would make the local one conflicted too.
  ///
  /// In en, this message translates to:
  /// **'{remote}’s {name} moved two ways since your last fetch. Fetching brings it up to date.'**
  String pushHelpRemoteConflicted(String name, String remote);

  /// Story 11.22: plain explanation under jj's 'has no description' commit check.
  ///
  /// In en, this message translates to:
  /// **'jj won’t push a commit without a description (Git: commit message). Describe it first, or allow it.'**
  String get pushHelpNoDescription;

  /// Story 11.22: plain explanation under jj's 'has no description' commit check when the commit is @.
  ///
  /// In en, this message translates to:
  /// **'jj won’t push a commit without a description (Git: commit message). @ is your working copy: after a commit jj starts a new, empty change on top, so your work is in its parent.'**
  String get pushHelpNoDescriptionWorkingCopy;

  /// Story 11.22: plain explanation under jj's 'has no author and/or committer set' commit check.
  ///
  /// In en, this message translates to:
  /// **'Git would take your name from user.name and user.email; jj needs them set too (Settings › General).'**
  String get pushHelpNoAuthor;

  /// Story 11.22: plain explanation under jj's 'has conflicts' commit check.
  ///
  /// In en, this message translates to:
  /// **'jj keeps conflicts inside commits instead of stopping a rebase; resolve them before you share the commit.'**
  String get pushHelpConflicts;

  /// Story 11.22: plain explanation under the revsets.git-sign-on-push note of the Push sheet.
  ///
  /// In en, this message translates to:
  /// **'Like git commit -S, but at push time: jj signs only what you share, so your local work stays unsigned until then.'**
  String get pushHelpSigning;

  /// Story 11.22: plain explanation under jj's 'is private' commit check.
  ///
  /// In en, this message translates to:
  /// **'Your git.private-commits setting keeps this commit off remotes.'**
  String get pushHelpPrivate;

  /// Story 11.22: fix-it chip that runs jj git fetch.
  ///
  /// In en, this message translates to:
  /// **'Fetch'**
  String get pushFixFetch;

  /// Story 11.22: clause of the Opened toast after a conversion left one remote bookmark untracked.
  ///
  /// In en, this message translates to:
  /// **'{name} isn’t tracked'**
  String toastOpenedUntrackedOne(String name);

  /// Story 11.22: clause of the Opened toast after a conversion left several remote bookmarks untracked.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} remote bookmark isn’t tracked} other{{count} remote bookmarks aren’t tracked}}'**
  String toastOpenedUntrackedMany(int count);

  /// Story 11.22: the explanation in the tooltip of the Opened toast with untracked remote bookmarks.
  ///
  /// In en, this message translates to:
  /// **'In Git a branch follows its remote counterpart; in jj a local bookmark does so only once you track it — then fetches and pushes keep them together.'**
  String get toastUntrackedHelp;

  /// Story 11.22: Opened toast action tracking the one untracked remote bookmark.
  ///
  /// In en, this message translates to:
  /// **'Track'**
  String get toastTrack;

  /// Story 11.22: Opened toast action tracking every untracked remote bookmark.
  ///
  /// In en, this message translates to:
  /// **'Track all'**
  String get toastTrackAll;

  /// Tooltip of an Undo button (toast, Undo timeline), above the command jj undo: what it does.
  ///
  /// In en, this message translates to:
  /// **'Takes back the last operation.'**
  String get tipUndo;

  /// Tooltip of the Undo button on the toast that says a whitespace-mode switch cleared the picks: what it does.
  ///
  /// In en, this message translates to:
  /// **'Switches the whitespace mode back and restores the cleared picks.'**
  String get tipUndoPicksCleared;

  /// Tooltip of a Redo button (toast, Undo timeline), above the command jj redo: what it does.
  ///
  /// In en, this message translates to:
  /// **'Brings back what the last undo took back.'**
  String get tipRedo;

  /// Tooltip of the failed-fetch toast's Retry button, above the command jj git fetch.
  ///
  /// In en, this message translates to:
  /// **'Tries again to download new commits and bookmarks from the remotes.'**
  String get tipRetryFetch;

  /// Tooltip of Update working copy and of its failure toast's Retry, above jj workspace update-stale; @ is the working copy.
  ///
  /// In en, this message translates to:
  /// **'Brings the files on disk up to date with the repository’s @.'**
  String get tipUpdateStale;

  /// Tooltip of the Opened toast's Track / Track all button, above jj bookmark track; count is the number of untracked remote bookmarks.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Keeps your local bookmark updated from the remote on future fetches (Git: upstream tracking).} other{Keeps your local bookmarks updated from their remotes on future fetches (Git: upstream tracking).}}'**
  String tipTrackOpened(int count);

  /// Tooltip of the inspector's New change / New change on top, above jj new.
  ///
  /// In en, this message translates to:
  /// **'Starts an empty change on top of this one.'**
  String get tipNewOnThis;

  /// Tooltip of a bookmark's or tag's New change here, above jj new; 'this' is the bookmark or tag.
  ///
  /// In en, this message translates to:
  /// **'Starts an empty change on top of the commit this points at.'**
  String get tipNewHere;

  /// Tooltip of the inspector's Edit, above jj edit.
  ///
  /// In en, this message translates to:
  /// **'Makes this change your working copy, so your edits go into it (Git: checkout).'**
  String get tipEdit;

  /// Tooltip of the inspector's Abandon, above jj abandon.
  ///
  /// In en, this message translates to:
  /// **'Removes this change; its descendants move onto its parent.'**
  String get tipAbandon;

  /// Tooltip of the inspector's Squash split button, above jj squash.
  ///
  /// In en, this message translates to:
  /// **'Moves this change’s work into its parent (Git: squash, fixup).'**
  String get tipSquash;

  /// Tooltip of the inspector's describe form Save, above jj describe.
  ///
  /// In en, this message translates to:
  /// **'Sets this change’s description (Git: commit --amend).'**
  String get tipDescribe;

  /// Tooltip of the inspector's squash form confirm button, above jj squash.
  ///
  /// In en, this message translates to:
  /// **'Moves this change’s work into its parent, with the description written here.'**
  String get tipSquashWithDescription;

  /// Tooltip of the inspector Squash menu's Absorb into ancestors row (jj absorb).
  ///
  /// In en, this message translates to:
  /// **'Moves each part of this change into the earlier change that last touched those lines.'**
  String get tipAbsorb;

  /// Tooltip of the composer's Discard, above jj restore.
  ///
  /// In en, this message translates to:
  /// **'Sets the picked parts back to the parent’s content (Git: restore).'**
  String get tipDiscard;

  /// Tooltip of the composer's Commit, above jj commit; @ is the working copy.
  ///
  /// In en, this message translates to:
  /// **'Puts the picked parts into a change with this description; the rest stays in a new @ (Git: commit).'**
  String get tipCommit;

  /// Tooltip of the composer's Commit all, above jj commit; @ is the working copy.
  ///
  /// In en, this message translates to:
  /// **'Records all your work under this description and starts a new, empty @ on top (Git: commit).'**
  String get tipCommitAll;

  /// Tooltip of the composer's Split, above jj split.
  ///
  /// In en, this message translates to:
  /// **'Splits the picked parts off into a change of their own, with this description.'**
  String get tipSplit;

  /// Tooltip of an Undo timeline row's Restore to here, above jj op restore.
  ///
  /// In en, this message translates to:
  /// **'Sets the whole repository back to how it was after this operation; you can undo that too.'**
  String get tipRestoreOperation;

  /// Tooltip of an Undo timeline row's Show changes, above jj op show.
  ///
  /// In en, this message translates to:
  /// **'Lists what this operation changed.'**
  String get tipShowOperation;

  /// Tooltip of Settings › Remotes' Add remote row, above jj git remote add.
  ///
  /// In en, this message translates to:
  /// **'Adds a repository under a name, to fetch from and push to.'**
  String get tipAddRemote;

  /// Tooltip of Track on a remote bookmark, above jj bookmark track.
  ///
  /// In en, this message translates to:
  /// **'Makes a local bookmark of this name follow this remote one: a fetch moves it (Git: upstream tracking).'**
  String get tipTrackBookmark;

  /// Tooltip of Track on a remote tag, above jj tag track.
  ///
  /// In en, this message translates to:
  /// **'Makes a local tag of this name follow this remote one: a fetch moves it.'**
  String get tipTrackTag;

  /// Tooltip of Untrack on a tracked remote bookmark, above jj bookmark untrack.
  ///
  /// In en, this message translates to:
  /// **'Stops keeping your local bookmark in step with this remote one; both stay where they are.'**
  String get tipUntrackBookmark;

  /// Tooltip of Untrack on a tracked remote tag, above jj tag untrack.
  ///
  /// In en, this message translates to:
  /// **'Stops keeping your local tag in step with this remote one; both stay where they are.'**
  String get tipUntrackTag;

  /// Tooltip of Delete… on a local bookmark, above jj bookmark delete.
  ///
  /// In en, this message translates to:
  /// **'Deletes the bookmark; its commit stays (Git: delete a branch).'**
  String get tipDeleteBookmark;

  /// Tooltip of Delete… on a local tag, above jj tag delete.
  ///
  /// In en, this message translates to:
  /// **'Deletes the tag; its commit stays.'**
  String get tipDeleteTag;

  /// Tooltip of the small checkbox of a Push row's line, and of its text, while it is off.
  ///
  /// In en, this message translates to:
  /// **'{name} isn’t on {remote} yet, and jj doesn’t create it there by itself. Pick this line to create it there.'**
  String tipPushNotCreated(String name, String remote);

  /// Tooltip of the small checkbox of a Push row's line, and of its text, while it is on; above jj bookmark track while the push runs that first.
  ///
  /// In en, this message translates to:
  /// **'Push creates {name} on {remote}. From then on jj git push keeps it up to date there too.'**
  String tipPushCreated(String name, String remote);

  /// Tooltip of the Push sheet's Fetch fix-it, above jj git fetch.
  ///
  /// In en, this message translates to:
  /// **'Downloads the remote’s current state, so jj sees what changed there.'**
  String get tipPushFixFetch;

  /// Tooltip of a Push sheet remote chip jj git push uses without --remote.
  ///
  /// In en, this message translates to:
  /// **'Pushes to {remote}, a default remote.'**
  String tipPushRemoteDefault(String remote);

  /// Tooltip of a Push sheet remote chip that is not a default remote, above its --remote flag.
  ///
  /// In en, this message translates to:
  /// **'Pushes to {remote} too.'**
  String tipPushRemoteExtra(String remote);

  /// Tooltip of the Push sheet's Allow chip, above --allow-empty-description.
  ///
  /// In en, this message translates to:
  /// **'Pushes commits without a description anyway.'**
  String get tipPushAllowEmptyDescription;

  /// Tooltip of the Push sheet's Allow chip, above --allow-private.
  ///
  /// In en, this message translates to:
  /// **'Pushes private commits anyway.'**
  String get tipPushAllowPrivate;

  /// Tooltip of the Push sheet's Allow chip, above --allow-conflicts.
  ///
  /// In en, this message translates to:
  /// **'Pushes commits with conflicts anyway.'**
  String get tipPushAllowConflicts;

  /// Tooltip of the Projects window's Clone button, above jj git clone.
  ///
  /// In en, this message translates to:
  /// **'Copies the remote repository into the folder and opens it as a project (Git: clone).'**
  String get tipClone;

  /// Tooltip of a graph search menu's view row, above the jj log command it shows.
  ///
  /// In en, this message translates to:
  /// **'Shows these changes in the graph.'**
  String get tipLogVariant;

  /// Tooltip of the graph search's filter footer, above the jj log command of the filter.
  ///
  /// In en, this message translates to:
  /// **'Shows only the changes this filter matches.'**
  String get tipFilter;
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
