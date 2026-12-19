// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:ui' show ViewFocusEvent, ViewFocusState;

import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:logging/logging.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_shell/zanshin_shell.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../clock.dart';
import '../../jj_error_text.dart';
import '../../jj_message_text.dart';
import '../../l10n/strings.dart';
import '../window/app_window_actions.dart';
import '../window/app_windows.dart' show AppWindows, LeaveKind, mainWindowKey, projectsWindowKey;
import '../window/leave_operation.dart';
import 'project_registry.dart';
import 'project_repos.dart' show CloneTicket;
import 'project_session.dart';
import 'projects_environment.dart';
import 'projects_item.dart';
import 'projects_search_focus.dart';
import 'projects_tree.dart';
import 'projects_work.dart';
import 'relative_time.dart';

part 'projects_window.factory.dart';

final _log = Logger('zanshin.projects');

/// The Projects window's content (epics.md Story 11.6 with its design update 2026-10-16; DS
/// components/window/Window.prompt.md:14-23, window.css:26-43; ui_kits/desktop/dialogs.jsx:13-58, kit.css:192-202).
/// It assumes no window: it fills what it is given (a catalogue panel, a catalogue window, the app's `projects` dialog
/// window of Story 11.12) and lays itself out on [ZsWindowScaffold]'s sidebar form, titled "Projects": the scaffold
/// paints the window fill, the 52 pt header row on the traffic-light block's centre line with its hairline, the
/// sidebar's `--fl-border` hairline on its right and its empty 52 pt top, where a window's traffic lights sit; the
/// header's empty space and that top drag the window. Tab runs through the main column — the header's controls, then
/// the body — before the sidebar.
///
/// **Sidebar** (200): the brand — the 32 px Nami chip, "Zanshin", the version line "‹version› · Build ‹build›" (the
/// splash's) and below it "jj-lib ‹version›" (Claude's proposal) —, the navigation — Projects (current, `--fl-on`) and
/// Settings…, which opens Settings on the tab shown last through the window's [AppWindowActionsScope] and is disabled
/// without one — and the identity footer: `user.name` and `user.email` with an avatar, or the jj CLI's phrase for what
/// is missing with "Set identity…" (Settings' General tab) inside an [AppWindowActionsScope] (Claude's proposal). A
/// failed read hides the footer.
///
/// **Header** (the scaffold's): "Projects" at sidebar + 12 (600 13/1.2, `--text-dim` in an inactive window), then the
/// controls — the search (230; not focused on open — Ralph, 2026-10-29; Esc clears it and never closes; ↓ moves into
/// the tree), Add folder (the gold primary), Clone… and New group (ghost, icon-only). Below 800 wide the search is 120
/// and Clone… icon-only (Claude's proposal from the floating export's `geo.w < 800`, design/windows.jsx:149).
///
/// **Adding** (CLI parity, FR-JJ-17): Add folder, a Finder drop and the tree's Open detect first. A jj workspace is
/// registered (canonical path) and opened; a Git repository gets the offer to convert it (`jj git init --colocate`), a
/// plain folder the offer to create one (`jj git init --no-colocate`), a folder inside a repository the offer to add
/// that repository — sheets (`ZsConfirmDialog`, tone standard) showing the exact command; Cancel changes nothing. Offers
/// show one after another, in the order they came; while one waits or shows, the same offer about its folder is not added
/// again. jj's warnings about a new project show in the project window's toast, also when the project is only listed
/// ([ProjectSession.reportListed]). New projects land in the selected group, else at the top level (Claude's proposal); a
/// drop lands where `tree_drop_placement.dart` places it. Several dropped folders register their jj workspaces without
/// opening them and skip what the list holds; one dropped folder opens.
///
/// **A failure** — a project that does not open, also one opened outside this window, a missing folder, a failed clone
/// or creation — shows in a dialog over this window (`ZsConfirmDialog`, tone standard): its title, jj's error, hints and
/// warnings, and OK. Failures show one after another, in the order they came, and each waits while an offer, a question,
/// the folder picker or the leave sheet stands on this window; an offer that comes meanwhile waits for the open one. A
/// failure about opening a project goes once that project opens, any about a project once a clone or creation made it or
/// it was removed from the list.
///
/// **A broken config file** that keeps a project from opening, or a creation from running: the failure's dialog names
/// the file and has "Open config file", which shows it in Settings once the dialog is gone. Saving it there opens the
/// project when none is open; a creation is not repeated ([ProjectSession.configFileSaved]). Cancel ends that repair, as
/// do a failure of another project and Remove from list.
///
/// **Clone…** opens an inline form under the header: the URL, the destination (mono; pre-filled
/// `‹last parent or ~›/‹name›` by the CLI's rule), Choose…, Cancel and Clone (gold, busy while it runs; its tooltip the
/// `jj git clone --no-colocate` command); while it runs a progress bar shows its live progress and Cancel stops it,
/// which ends it without a failure. Clone is the form's default button: ↩ anywhere in the form runs it; while Clone is
/// off or busy, ↩ does nothing. **New group** names a group inline, last inside the selected group, else
/// inside the selected project's group, else at the top level (Story 11.15 item 2). The tree's row menus rename,
/// delete and move rows (Story 11.15); every move selects the moved row, and a click below the rows clears the
/// selection. Delete group and Remove from list ask first (`ZsConfirmDialog`, tone destructive; Ralph, 2026-10-29):
/// neither has an undo.
///
/// **Closing** (the red button and ⌘W, through [windows]' close handler): the window closes at once, unless a clone or
/// a creation (init, convert) runs; then the app's leave sheet asks on this window ([ProjectsWork.askProjectsClose]):
/// Cancel, Stop and Close (not for a creation) and Wait and Close. The clone or creation is reported to [work] from its
/// start to its end, with its progress, its Stop (the form's Cancel) and its Retry (the same URL, destination and
/// group; for a creation the same folder and place), so quitting asks about it too. While that sheet waits it shows the
/// work's failure, which then has no dialog of its own here, except for the config file it leads to when the user keeps
/// the window open ([ProjectsOperation.seen], [ProjectsOperation.answered]). A failure or an offer nobody has seen yet
/// keeps the window, so its dialog shows first. With no project window open or on its way, the app ends with this window:
/// the close guards are then asked last, as on a quit ([AppWindows.mayClose]), and one that refuses keeps the window.
/// **Opening** a project here (a double-click, ••• › Open, Add folder, an
/// offer's confirm) asks the same sheet first while a clone or creation runs ([ProjectsWork.askProjectsOpen]), with
/// Open verbs; a clone or creation that ends while it shows is only listed, so the chosen project opens instead. One
/// added folder is checked before that sheet: one that would not open gets its offer or failure instead, and only the
/// offer's confirm asks. A clone or creation that ends during the check, behind another folder's offer, the folder
/// picker or a failure is only listed too, as is one that ends while a quit or the close of the open project waits. Any
/// other that succeeds switches to its project, and only then, once, the questions about leaving the open project come;
/// when one is refused, or one of those cases came up while they showed, the new project is only listed. One that ends
/// while neither this window nor one of its own dialogs is key waits in the list, as those questions would interrupt the
/// user elsewhere: the last such project opens once this window is key again and nothing stands on it. It stays only
/// listed when another project opened by then, when a failure waits, or when this window closed. The clone form closes
/// after every clone that succeeded, opened or only listed, and stays filled after any other. A question about leaving
/// the open project while a push or fetch runs takes the place of a close sheet that waits, which comes back after the
/// answer.
///
/// An open reaches [onOpened] after the last failure's dialog and the last offer, unless its project is closed again by
/// then (the app's window coordinator closes the `projects` dialog window there). An open does not reach it when another
/// clone or creation runs as the project opens, or at the end of that last dialog: the window stays, as a failure of that
/// one needs it, until that one opens its own project or the user closes the window. Nor does it when the user then
/// answers Keep Open to a failure in the leave sheet. The identity is read again whenever the window becomes key, the
/// "last opened" labels each minute ([clock]), and while mounted the content registers its search with [searchFocus]
/// (Edit › Find).
/// Identifiers: `projects-window` (also the root's key), `projects-search`, `projects-add-directory`,
/// `projects-clone`, `projects-new-group`, `projects-settings`, `projects-identity-settings`, `projects-failure`,
/// `projects-offer`, `projects-clone-url`, `projects-clone-destination`, `projects-clone-choose`,
/// `projects-clone-submit`, `projects-clone-cancel`, `projects-drop-hint`, and the tree's.
// WHY: Flutter needs a State for the search's FocusNode and the search and clone fields' text controllers.
// ignore: extra_lints/avoid_stateful_widget
class ProjectsWindow extends StatefulWidget {
  /// The content over [session], [registry] and [environment].
  @assistedInject
  const ProjectsWindow({
    required this.session,
    required this.registry,
    required this.environment,
    required this.searchFocus,
    required this.windows,
    required this.work,
    @assisted this.onOpened,
    @assisted this.clock,
    @assisted super.key,
  });

  /// The sidebar's width (Window.prompt.md:23).
  static const double sidebarWidth = 200;

  /// Below this width the search narrows and Clone… loses its label (Claude's proposal; design/windows.jsx:149).
  static const double narrowWidth = 800;

  /// The search's width, and its width below [narrowWidth] (`flex:0 1 230px;min-width:120px`, design/windows.css:61).
  static const double searchWidth = 230;

  /// The narrow search's width.
  static const double searchNarrowWidth = 120;

  /// Opens, creates and closes projects.
  final ProjectSession session;

  /// The projects and groups the tree shows.
  final ProjectRegistry registry;

  /// The version, the identity, the folder picker and Reveal in Finder.
  final ProjectsEnvironment environment;

  /// Where the content registers its search for Edit › Find while it is mounted.
  final ProjectsSearchFocus searchFocus;

  /// The app's windows: the Projects window's close handler.
  final AppWindows windows;

  /// Where the running clone or creation is reported, and closing asks.
  final ProjectsWork work;

  /// Runs with the outcome of the last open or creation that opened its project, once the window may close: no failure
  /// and no offer is left. It does not run for a project that is closed again by then, for one that opened while another
  /// clone or creation ran, nor once the user answered Keep Open to a later failure in the leave sheet.
  final ValueChanged<ProjectOpened>? onOpened;

  /// "Now" for the "last opened" labels, read again each minute; `DateTime.now` when null.
  final Clock? clock;

  @override
  State<ProjectsWindow> createState() => ProjectsWindowState();
}

enum _OfferKind {
  convert,
  init,
  enclosing,
  clone,
  open;

  /// Whether it opens a project that exists; the others make one.
  bool get opens => this == enclosing || this == open;
}

/// An offer sheet waiting for the user: create or add [path] at [placement]; [inside] is the folder that was chosen
/// when [path] is the repository around it.
class _Offer {
  _Offer(this.kind, this.path, this.placement, {this.inside});

  final _OfferKind kind;
  final String path;
  final String? inside;
  final ProjectsPlacement placement;

  /// Completes once the sheet is gone: with what confirming ran into, or null when it was cancelled.
  final result = Completer<ProjectOpenOutcome?>();
  ProjectOpenOutcome? outcome;
  var busy = false;
  var closing = false;

  /// The creation confirming started (init, convert), as reported to the leave sheet.
  ProjectsOperation? creation;
}

/// A list edit waiting for its confirmation sheet: Delete group or Remove from list, which have no undo.
class _Question {
  _Question(this.title, this.confirm, this.body, this.run);

  final String title;
  final String confirm;
  final InlineSpan body;
  final VoidCallback run;
  var closing = false;
  var confirmed = false;
}

/// A failure whose dialog waits or shows: a [title] and [lines], shown verbatim, about [project] (its registry key). It
/// leads to the [broken] config file that caused it, when Settings can edit that file.
class _Failure {
  _Failure({
    required this.title,
    required this.lines,
    required this.project,
    required this.opens,
    this.broken,
    this.operation,
  });

  final String title;
  final List<String> lines;
  final String project;

  /// Whether [project] did not open, so the failure is no longer true once it does.
  final bool opens;
  final _BrokenFile? broken;

  /// The clone or creation that failed, whose failure the leave sheet may show instead.
  final ProjectsOperation? operation;
  var closing = false;

  /// Whether the user chose to open the [broken] file, which happens once the dialog is gone.
  var opensFile = false;
}

typedef _FailureTest = bool Function(_Failure failure);

/// A broken config file that Settings can edit: the `repair` its button starts, and whose file it is.
typedef _BrokenFile = ({ProjectRepair repair, ConfigScope scope});

/// Reports each open to its listener, the content's state, which hands it to [ProjectsWindow.onOpened].
class _Opens extends ChangeNotifier {
  /// The open reported last.
  ProjectOpened? last;

  void report(ProjectOpened outcome) {
    last = outcome;
    notifyListeners();
  }
}

/// The window content's state; its [controller] holds the flows, the fields and the catalogue's entry points.
class ProjectsWindowState extends State<ProjectsWindow> {
  /// The content's logic and UI state, which lives and dies with this state.
  // WHY: the test seam the tests read; the catalogue reads it through a GlobalKey to show a window's flows.
  // ignore: extra_lints/prefer_widget_private_members
  late final controller = ProjectsWindowController._(
    session: widget.session,
    registry: widget.registry,
    environment: widget.environment,
    searchFocus: widget.searchFocus,
    windows: widget.windows,
    work: widget.work,
    clock: widget.clock ?? DateTime.now,
  );

  @override
  void initState() {
    super.initState();
    controller
      .._opens.addListener(() => widget.onOpened?.call(controller._opens.last!))
      .._attach();
  }

  /// The window became key again (its appearance turned active): the identity is read once more, so an edit made
  /// meanwhile — in another window or by the CLI — shows (there is no config-change event). The strings are kept for
  /// the sheets that reads and listeners show.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    controller._dependenciesChanged(
      inactive: ZsAppearance.of(context).inactive,
      strings: context.l10n,
      view: View.of(context).viewId,
    );
  }

  @override
  void didUpdateWidget(ProjectsWindow oldWidget) {
    super.didUpdateWidget(oldWidget);
    controller._follow(
      session: widget.session,
      registry: widget.registry,
      environment: widget.environment,
      searchFocus: widget.searchFocus,
    );
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => _Content(controller: controller),
  );
}

/// The Projects window content's flows — adding, the offer sheets, clone, the list edits — its reads (versions,
/// identity), its search and clone fields and what the view shows. It keeps its window's inputs and strings as last
/// handed in, reports each open through [_opens], answers its tree as its [ProjectsTreeHost], and notifies where the
/// content used to rebuild. [focusSearch], [search], [addDirectory], [openCloneForm], [submitClone], [previewDrop],
/// [requestClose] and [renameGroup] are how Edit › Find and the catalogue reach the content.
class ProjectsWindowController extends ChangeNotifier with WidgetsBindingObserver implements ProjectsTreeHost {
  ProjectsWindowController._({
    required this._session,
    required this._registry,
    required this._environment,
    required ProjectsSearchFocus searchFocus,
    required this._windows,
    required this._work,
    required this._clock,
  }) : _editFind = searchFocus;

  final _opens = _Opens();
  final AppWindows _windows;
  final ProjectsWork _work;
  final Clock _clock;
  final _search = ZsTextEditingController();
  final _searchFocus = FocusNode(debugLabel: 'projects search');
  final _tree = GlobalKey<ProjectsTreeState>();
  final _cloneUrl = ZsTextEditingController();
  final _cloneUrlFocus = FocusNode(debugLabel: 'projects clone url');
  final _cloneDestination = ZsTextEditingController();
  final _collapsed = <String>{};

  /// The failures in the order they came, the shown one ([_shownFailure]) included until its dialog is gone.
  final _failures = <_Failure>[];

  /// The offers in the order they came, the open one ([_offer]) included until its sheet is gone.
  final _offers = <_Offer>[];

  ProjectSession _session;
  ProjectRegistry _registry;
  ProjectsEnvironment _environment;

  /// Where the search is registered for Edit › Find.
  ProjectsSearchFocus _editFind;

  /// The window's strings, for what reads, flows and listeners show.
  late AppLocalizations _strings;

  String? _selected;
  ProjectsNewGroupItem? _newGroup;
  String? _renaming;
  _Question? _question;

  /// The failure whose dialog is open.
  _Failure? _shownFailure;

  /// The Flutter view of the window, whose focus events say whether it is the key window.
  late int _view;

  /// Whether the window is the key window; before the first focus event every window counts as key.
  var _key = true;

  /// The view of this window's own confirmation while that is the key window: in the app each one is a window of its
  /// own, over this one.
  int? _confirmationView;

  /// The clone or creation that ended last while the user was away from this window, which only joined the list, and its
  /// project's path once that is listed. It opens when the user comes back ([_openMadeAway]).
  ({ProjectsOperation operation, String? path})? _madeAway;

  /// Whether Open config file left failures waiting: their dialogs wait until another window took the keyboard, as this
  /// window is key for a moment when the dialog's window closes, before Settings comes in front.
  var _awayForFile = false;

  /// The last open, which [ProjectsWindow.onOpened] hears once no failure and no offer is left: the window closes there,
  /// and they with it. Null again when the project closes meanwhile, or when the user keeps the window open after a
  /// failure the leave sheet showed. `operation` is the clone or creation that made the project; it may not have ended
  /// yet when the open is reported.
  ({ProjectOpened opened, ProjectsOperation? operation})? _waitingOpen;

  /// How many added folders are being checked ([_mayOpenAdded]).
  var _checking = 0;

  /// Whether the folder picker stands on the window ([_pickFolder]).
  var _picking = false;

  /// "Now" for the "last opened" labels; [_tick] reads it again each minute, so an idle window stays current.
  late DateTime _now = _clock();
  Timer? _tick;

  var _cloneOpen = false;

  /// The running clone's progress and Cancel; null while none runs.
  CloneTicket? _cloneTicket;
  var _destinationEdited = false;
  String? _lastParent;

  var _outerDrop = false;
  var _rowDrop = false;

  String? _version;
  String? _jjLibVersion;
  JjIdentity? _identity;
  String? _identityRoot;
  var _identityRead = 0;

  /// Whether the window was inactive at the last dependency change; null before the first.
  bool? _inactive;

  /// While several dropped folders run their flows: the opens a confirmed offer made, which [ProjectsWindow.onOpened]
  /// hears once the whole batch is through, so a host that closes the window there never cuts it short.
  List<ProjectOpened>? _batchOpened;

  // A read or a flow may still finish after dispose.
  var _disposed = false;

  bool get _cloneBusy => _cloneTicket != null;

  /// The offer whose sheet is open, or shows once the open failure's dialog is gone; the others wait behind it.
  _Offer? get _offer => _offers.firstOrNull;

  /// The group the selection names, which new projects and groups go into; null for the top level.
  String? get _targetGroup {
    final String? selected = _selected;
    return selected != null && selected.startsWith('group:') ? selected.substring('group:'.length) : null;
  }

  /// Where New group puts the group (Story 11.15 item 2): into a selected group, else into a selected project's
  /// group, else the top level (null).
  String? get _newGroupParent {
    final String? selected = _selected;
    if (selected != null && selected.startsWith('project:')) {
      return _registry.entry(selected.substring('project:'.length))?.group;
    }
    return _targetGroup;
  }

  /// The end of every parent: past the last member.
  int get _end {
    final ProjectsSettings registry = _registry.value;
    return registry.projects.length + registry.groups.length;
  }

  /// The destination as typed, made absolute (Claude's proposal; the window has no working directory a shell would
  /// resolve it against): a leading `~` is the home folder, and a relative path lies in the home folder.
  String get _destination {
    final String typed = _cloneDestination.text.trim();
    final String home = _environment.home;
    if (typed.isEmpty || typed.startsWith('/')) {
      return typed;
    }
    if (typed == '~') {
      return home;
    }
    final String rest = typed.startsWith('~/') ? typed.substring(2) : typed;
    return home.endsWith('/') ? '$home$rest' : '$home/$rest';
  }

  String get _cloneCommand =>
      'jj git clone --no-colocate ${shellQuote(_cloneUrl.text.trim())} ${shellQuote(_destination)}'; // l10n-ignore: the jj command

  /// Focuses the search with its text selected (Edit › Find ⌘F while Projects is key, Story 11.13).
  void focusSearch() {
    _searchFocus.requestFocus();
    _search.selection = TextSelection(baseOffset: 0, extentOffset: _search.text.length);
  }

  /// Shows the tree filtered by [query], as if it were typed.
  void search(String query) {
    _search.text = query;
    notifyListeners();
  }

  /// Runs Add folder's flow for [path], as if the folder picker had answered it.
  Future<void> addDirectory(String path) => _addFolders(<String>[path], (group: _targetGroup, index: null));

  /// Opens the clone form with the cursor in its URL field, its URL [url] when given.
  void openCloneForm({String? url}) {
    _cloneOpen = true;
    _cloneUrlFocus.requestFocus();
    notifyListeners();
    if (url != null) {
      _cloneUrl.text = url;
      _urlChanged(url);
    }
  }

  /// Presses the clone form's Clone.
  Future<void> submitClone() => _submitClone();

  /// Shows the drop hint as a Finder drag over the window does.
  void previewDrop() {
    _outerDrop = true;
    notifyListeners();
  }

  /// Asks to close the window as its red button and ⌘W do.
  Future<void> requestClose() => _closeRequested();

  /// Starts renaming the group [id] in its row, as its Rename… does (Story 11.15 item 4).
  @override
  void renameGroup(String id) {
    _newGroup = null;
    _renaming = id;
    _selected = 'group:$id';
    notifyListeners();
  }

  @override
  void select(String id) {
    _selected = id;
    notifyListeners();
  }

  @override
  void deselect() {
    _selected = null;
    notifyListeners();
  }

  /// A search shows every group open; a toggle then would flip a state nobody sees until it is cleared.
  @override
  void toggle(String group) {
    if (_search.text.trim().isNotEmpty) {
      return;
    }
    if (!_collapsed.remove(group)) {
      _collapsed.add(group);
    }
    notifyListeners();
  }

  @override
  void openProject(ProjectEntry entry) => unawaited(_openEntry(entry));

  @override
  void revealProject(ProjectEntry entry) => unawaited(_environment.revealInFinder(entry.path));

  @override
  void newGroupFor(ProjectsItem item) => _startNewGroup(parent: _parentOfItem(item), moving: item);

  @override
  void moveItem(ProjectsItem item, ProjectsPlacement placement) => unawaited(_moveItem(item, placement));

  @override
  void dropFolders(List<String> paths, ProjectsPlacement placement) => unawaited(_addFolders(paths, placement));

  @override
  void commitNewGroup(String name) => unawaited(_commitNewGroup(name));

  @override
  void cancelRename() {
    _renaming = null;
    notifyListeners();
  }

  @override
  void cancelNewGroup() {
    _newGroup = null;
    notifyListeners();
  }

  @override
  void dropHover({required bool hovering}) {
    _rowDrop = hovering;
    notifyListeners();
  }

  /// Move to group ›: last in [group] (the top level when null); the place the row is in already changes nothing.
  @override
  void moveToGroup(ProjectsItem item, String? group) {
    if (group != _parentOfItem(item)) {
      unawaited(_moveItem(item, (group: group, index: null)));
    }
  }

  @override
  void commitRename(String group, String name) {
    _renaming = null;
    notifyListeners();
    unawaited(_registry.renameGroup(group, name));
  }

  /// Delete group asks first (Ralph, 2026-10-29).
  @override
  void deleteGroup(String group) {
    final ProjectGroup? found = _registry.value.groups.where((g) => g.id == group).firstOrNull;
    if (found == null) {
      return;
    }
    final AppLocalizations strings = _strings;
    _question = _Question(
      strings.deleteGroupTitle(found.name),
      strings.deleteGroup,
      TextSpan(text: strings.deleteGroupBody),
      () => _deleteGroup(group),
    );
    notifyListeners();
  }

  /// Remove from list asks first (Ralph, 2026-10-29); the repository stays on disk.
  @override
  void removeProject(ProjectEntry entry) {
    _question = _Question(
      _strings.removeProjectTitle(entry.name),
      _strings.removeProjectConfirm,
      TextSpan(
        children: slotSpans(_strings.removeProjectBody(slot(0)), <InlineSpan>[
          TextSpan(text: displayPath(entry.path, _environment.home), style: ZsType.id),
        ]),
      ),
      () {
        if (_selected == 'project:${entry.path}') {
          _selected = null;
          notifyListeners();
        }
        _dropWaiting((failure) => failure.project == entry.path);
        // Saving the config file must not bring the project back.
        _dropRepairOf(entry.path);
        unawaited(_registry.remove(entry.path));
      },
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    // A clone or creation that ends from now on is only listed: the user closed its window.
    _key = false;
    _confirmationView = null;
    WidgetsBinding.instance.removeObserver(this);
    _work.removeListener(_showNextFailure);
    _unlisten(_session);
    // The window is gone: a later save must not open a project unasked.
    _session.dropRepair();
    _environment.configWrites.removeListener(_configWritten);
    _editFind.unregister(focusSearch);
    _windows.setCloseHandler(projectsWindowKey, null);
    // A clone or creation still running stays on the leave sheet until it ends; a sheet shown here moves.
    _work.projectsWindowGone();
    // A creation through while its offer sheet leaves ends after that exit, which no longer comes; notifying the sheet
    // during this unmount would trip its overlay.
    if (_offer case _Offer(:final ProjectOpenOutcome outcome?, :final ProjectsOperation creation?, :final kind)) {
      scheduleMicrotask(() => _endWork(creation, outcome, kind));
    }
    _tick?.cancel();
    _opens.dispose();
    _search.dispose();
    _searchFocus.dispose();
    _cloneUrl.dispose();
    _cloneUrlFocus.dispose();
    _cloneDestination.dispose();
    super.dispose();
  }

  /// A focused view is the key window; another view's unfocus says nothing about this one. A waiting failure's dialog
  /// shows once this window is key, or else the project made while the user was away opens. Leaving it — for another
  /// window or another app — ends the wait of Open config file.
  @override
  void didChangeViewFocus(ViewFocusEvent event) {
    if (event.state == ViewFocusState.focused) {
      final String? key = _windows.keyOfView(event.viewId);
      _confirmationView = key != null && _windows.ownerOf(key) == projectsWindowKey ? event.viewId : null;
    } else if (event.viewId == _confirmationView) {
      _confirmationView = null;
    }
    if (event.state == ViewFocusState.focused && event.viewId != _view) {
      _key = false;
      _awayForFile = false;
    } else if (event.viewId == _view) {
      _key = event.state == ViewFocusState.focused;
      if (!_key) {
        _awayForFile = false;
      }
    }
    if (_key) {
      _showNextFailure();
    }
  }

  /// Follows the session, the leave sheet, failed opens, config writes and the window's focus, registers the search and
  /// the window's close handler, starts the minute tick and the reads, and shows the failed opens made before the
  /// content existed.
  void _attach() {
    final String? open = _session.current?.path;
    _selected = open == null ? null : 'project:$open';
    _listen(_session);
    final WidgetsBinding binding = WidgetsBinding.instance..addObserver(this);
    // A failure waits for the leave sheet.
    _work.addListener(_showNextFailure);
    _environment.configWrites.addListener(_configWritten);
    _editFind.register(focusSearch);
    _windows.setCloseHandler(projectsWindowKey, _closeRequested);
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      _now = _clock();
      notifyListeners();
    });
    unawaited(_readVersions());
    unawaited(_readIdentity(open));
    // After this frame: the failures are state of this window, set once it is built.
    binding.addPostFrameCallback((_) {
      if (!_disposed) {
        _takeFailedOpens();
      }
    });
  }

  /// Keeps the window's [strings] and [view], and reads the identity again when the window turns active after being
  /// inactive.
  void _dependenciesChanged({required bool inactive, required AppLocalizations strings, required int view}) {
    _strings = strings;
    _view = view;
    final bool? wasInactive = _inactive;
    _inactive = inactive;
    if (wasInactive == true && !inactive) {
      unawaited(_readIdentity(_session.current?.path));
    }
  }

  /// Takes the window's new inputs, moving the listeners and the search registration to a new session and search
  /// focus.
  void _follow({
    required ProjectSession session,
    required ProjectRegistry registry,
    required ProjectsEnvironment environment,
    required ProjectsSearchFocus searchFocus,
  }) {
    if (!identical(_session, session)) {
      _unlisten(_session);
      _listen(session);
    }
    if (!identical(_editFind, searchFocus)) {
      _editFind.unregister(focusSearch);
      searchFocus.register(focusSearch);
    }
    _session = session;
    _registry = registry;
    _environment = environment;
    _editFind = searchFocus;
  }

  void _listen(ProjectSession session) => session
    ..addListener(_sessionChanged)
    ..failedOpens.addListener(_takeFailedOpens)
    ..repaired.addListener(_repairOpened);

  void _unlisten(ProjectSession session) => session
    ..removeListener(_sessionChanged)
    ..failedOpens.removeListener(_takeFailedOpens)
    ..repaired.removeListener(_repairOpened);

  /// Each failed open made outside Projects (reopen-last, the Project menu's Recent, a save in Settings) shows the
  /// dialog an open from here shows. An open after a save keeps the placement of the one it repeats.
  void _takeFailedOpens() {
    for (final (:String path, :ProjectOpenOutcome outcome) in _session.takeFailedOpens()) {
      final ProjectRepair? repair = _session.repair.value;
      final ProjectsPlacement placement = repair?.path == path
          ? (group: repair?.group, index: repair?.index)
          : (group: null, index: null);
      unawaited(_handle(outcome, path, placement));
    }
  }

  /// Saving a repaired config file opened its project: the window ends as after an open from here.
  void _repairOpened() {
    if (_session.current != null) {
      _opened(const ProjectOpened(), made: _OfferKind.open);
    }
  }

  /// A config write in Settings (Story 11.7): the identity footer reads again.
  void _configWritten() => unawaited(_readIdentity(_session.current?.path));

  Future<void> _readVersions() async {
    final (String? version, String? jjLibVersion) = await (_environment.appVersion(), _environment.jjLibVersion()).wait;
    if (!_disposed) {
      _version = version;
      _jjLibVersion = jjLibVersion;
      notifyListeners();
    }
  }

  Future<void> _readIdentity(String? root) async {
    _identityRoot = root;
    final int read = ++_identityRead;
    JjIdentity? identity;
    try {
      identity = await _environment.identity(workspaceRoot: root);
    } on ZanshinFfiException catch (error, stack) {
      _log
        ..warning('reading the identity failed: ${error.code}')
        ..fine('identity failure', error, stack);
    }
    if (!_disposed && read == _identityRead) {
      _identity = identity;
      notifyListeners();
    }
  }

  /// The open project changed: the identity is read for it, and it is selected while nothing is (the initial selection
  /// is the open project, also when it opens after the content showed; Claude's proposal). With none open any more, an
  /// open that waits is not reported: the app would bring up a project window without a project. Another project that
  /// opened was the user's choice, so the one made while they were away stays listed; a close that held that one back is
  /// through once none is open.
  void _sessionChanged() {
    if (_session.repo == null) {
      _waitingOpen = null;
    }
    final String? root = _session.current?.path;
    if (root != _identityRoot) {
      unawaited(_readIdentity(root));
      _dropFailedOpens(root);
      if (root != null) {
        _madeAway = null;
      }
    }
    if (root != null && _selected == null) {
      _selected = 'project:$root';
      notifyListeners();
    }
    if (_session.repo == null) {
      _openMadeAway();
    }
  }

  /// Notes that [made] failed for the project at [path]; [operation] is its clone or creation. A pending repair of
  /// another project ends.
  void _note(
    String title,
    List<String?> lines, {
    required String path,
    required _OfferKind made,
    _BrokenFile? broken,
    ProjectsOperation? operation,
  }) {
    final String project = _session.projectKey(path);
    final ProjectRepair? repair = _session.repair.value;
    if (repair != null && repair.path != project) {
      _session.dropRepair();
    }
    if (_failures.isEmpty) {
      _awayForFile = false;
    }
    _failures.add(
      _Failure(
        title: title,
        lines: lines.nonNulls.where((line) => line.isNotEmpty).toList(),
        project: project,
        opens: made.opens,
        broken: broken,
        operation: operation,
      ),
    );
    _showNextFailure();
  }

  /// Shows the next failure's dialog, unless another dialog stands on this window, the leave sheet still answers for
  /// that failure, or the window is not key: a dialog locks the app, and over a window behind Settings or the project
  /// window it would pull this window in front. After Open config file it also waits until another window took the
  /// keyboard, so it shows when the user comes back. A failure the user knows from the leave sheet has no dialog, except
  /// for the config file it leads to, and that only while they have not answered it there; it counts as left while that
  /// sheet asks about it. With no failure and no offer left, a waiting open ends the window, unless another clone or
  /// creation runs by then, or the user chose Keep Open after such a failure; with none of those, the project made while
  /// the user was away opens ([_openMadeAway]). A failure that waits when they are back keeps that project listed.
  void _showNextFailure() {
    if (_failures.any(_keptOpen)) {
      _waitingOpen = null;
    }
    _dropWaiting(
      (failure) => (failure.operation?.answered ?? false) || (_keptOpen(failure) && failure.broken == null),
    );
    if (_failures.isEmpty) {
      if (_waitingOpen case (:final ProjectOpened opened, :final ProjectsOperation? operation) when _offer == null) {
        _waitingOpen = null;
        // The leave sheet's Retry may have started one since [_endWith] looked.
        if (!_work.workingBesides(operation)) {
          // Last: the window may close here.
          _opens.report(opened);
          return;
        }
      }
      _openMadeAway();
      return;
    }
    if (_key) {
      _madeAway = null;
    }
    final ProjectsOperation? operation = _failures.first.operation;
    if (!_key ||
        _awayForFile ||
        _shownFailure != null ||
        _offer != null ||
        _question != null ||
        _picking ||
        _work.onProjectsWindow ||
        (operation != null && _work.covers(operation))) {
      return;
    }
    _shownFailure = _failures.first;
    notifyListeners();
  }

  /// Whether the user chose Keep Open after [failure] in the leave sheet: it was seen there and is not answered.
  bool _keptOpen(_Failure failure) => switch (failure.operation) {
    final ProjectsOperation operation => operation.seen && !operation.answered && !_work.covers(operation),
    null => false,
  };

  /// Takes the failures that [test] matches away, unless their dialog is open.
  void _dropWaiting(_FailureTest test) =>
      _failures.removeWhere((failure) => !identical(failure, _shownFailure) && test(failure));

  /// The project at [path] is open: that it did not open is no longer true, also in the open dialog, which goes.
  void _dropFailedOpens(String? path) {
    bool untrue(_Failure failure) => failure.opens && failure.project == path;
    _dropWaiting(untrue);
    if (_shownFailure case final _Failure shown when untrue(shown)) {
      shown
        ..closing = true
        ..opensFile = false;
      notifyListeners();
    }
  }

  /// Ends a pending repair of the project [path].
  void _dropRepairOf(String path) {
    if (_session.repair.value?.path == path) {
      _session.dropRepair();
    }
  }

  /// OK, Cancel and Esc: the dialog goes, and a save repairs nothing any more.
  void _dismissFailure(_Failure failure) {
    _dropRepairOf(failure.project);
    failure.closing = true;
    notifyListeners();
  }

  void _chooseConfigFile(_Failure failure) {
    failure
      ..opensFile = true
      ..closing = true;
    notifyListeners();
  }

  /// The dialog is gone: Settings opens only now, as the focus returns to this window while the dialog leaves. The
  /// failures that wait behind Open config file show when the user comes back to this window; no dialog's close
  /// brings Settings to the front.
  void _failureClosed(_Failure failure, AppWindowActions? windows) {
    _failures.remove(failure);
    if (identical(_shownFailure, failure)) {
      _shownFailure = null;
    }
    notifyListeners();
    if (failure.broken case final _BrokenFile broken when failure.opensFile && windows != null) {
      _awayForFile = _failures.isNotEmpty;
      _showNextFailure();
      // After it: a waiting open, reported there, brings the project window to the front, and Settings must cover it.
      _openBrokenFile(broken, windows);
    } else {
      _showNextFailure();
    }
  }

  /// Open config file: Settings shows [broken]'s file, and saving it there opens the project.
  void _openBrokenFile(_BrokenFile broken, AppWindowActions windows) {
    final ProjectRepair repair = broken.repair;
    _session.startRepair(repair);
    final String path = repair.path;
    unawaited(
      broken.scope == ConfigScope.user
          ? windows.openSettings(target: SettingsTarget.userConfigFile)
          : windows.openProjectConfigFile((
              root: path,
              file: repair.file,
              name: _registry.entry(path)?.name ?? _nameOf(path),
            )),
    );
  }

  /// A Finder drag over the window shows the drop hint. While an offer or a failure's dialog is up the drop waits: the
  /// sheet answers first (Claude's proposal).
  bool _dragUpdate(FolderDragDetails details) {
    if (_offer != null || _shownFailure != null) {
      return false;
    }
    if (!_outerDrop) {
      _outerDrop = true;
      notifyListeners();
    }
    return true;
  }

  void _dragExit() {
    _outerDrop = false;
    notifyListeners();
  }

  void _dropped(FolderDragDetails details) {
    _outerDrop = false;
    notifyListeners();
    unawaited(_addFolders(details.paths, (group: null, index: null)));
  }

  /// ↓ in the search moves into the tree.
  KeyEventResult _searchKey(FocusNode node, KeyEvent event) {
    if (event is! KeyUpEvent && event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _tree.currentState?.controller.focusTabStop();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _searchChanged(String _) => notifyListeners();

  /// Clone… opens the form, or closes it while it is open.
  void _toggleCloneForm() => _cloneOpen ? _closeCloneForm() : openCloneForm();

  void _confirmQuestion(_Question question) {
    question
      ..confirmed = true
      ..closing = true;
    notifyListeners();
  }

  void _cancelQuestion(_Question question) {
    question.closing = true;
    notifyListeners();
  }

  /// The red button and ⌘W: the window closes at once, unless a clone or a creation runs; then the leave sheet asks. A
  /// failure or an offer nobody has seen yet keeps the window, so its dialog shows. Without a project window the app ends
  /// with this one, so the close guards are asked as on a quit.
  Future<void> _closeRequested() async {
    // Read before the sheet asks: an offer that comes up under it, or waits behind a failure's dialog, is not seen.
    final _Offer? seen = _shownFailure == null ? _offer : null;
    if (await _work.askProjectsClose() &&
        _failures.every((failure) => identical(failure, _shownFailure)) &&
        _offers.every((offer) => identical(offer, seen))) {
      // Last: Discard drops the edits at once, so none of this window's own checks above may refuse the close after it.
      final bool closes = _windows.isOpen(mainWindowKey) || await _windows.mayClose(kind: LeaveKind.quit);
      // A Projects window opened again while a guard asked is not the one the user closed.
      if (closes && !_disposed) {
        _windows.close(projectsWindowKey);
      }
    } else if (!_disposed && _shownFailure == null && _failures.isNotEmpty) {
      // The refused close shows why: the waiting failure, once this window is key.
      _awayForFile = false;
      _windows.activate(projectsWindowKey);
      _showNextFailure();
    }
  }

  /// Ends the clone or creation [operation], which the offer [made] ran into [outcome]. The project window tells of jj's
  /// warnings about a project that was only listed.
  void _endWork(ProjectsOperation operation, ProjectOpenOutcome outcome, _OfferKind made) {
    if (outcome case final ProjectAdded added when added.warnings.isNotEmpty) {
      _session.reportListed(_listedReport(made, added));
    }
    _work.endWork(operation, failure: _leaveFailure(outcome));
  }

  /// What the project window says about [added], which the offer [made] only listed.
  ProjectOpenReport _listedReport(_OfferKind made, ProjectAdded added) {
    final String name = _registry.entry(added.path)?.name ?? _nameOf(added.path);
    return ProjectOpenReport(
      name: name,
      title: switch (made) {
        _OfferKind.convert => _strings.projectsConverted(name),
        _OfferKind.init => _strings.projectsCreated(name),
        // Opening a project runs no operation that ends here.
        _OfferKind.clone || _OfferKind.enclosing || _OfferKind.open => _strings.projectsCloned(name),
      },
      warnings: added.warnings,
    );
  }

  /// The edit runs once the sheet is gone and focus is back at its opener, so the tree hands focus on from there.
  void _questionClosed(_Question question) {
    if (identical(_question, question)) {
      _question = null;
      notifyListeners();
    }
    if (question.confirmed) {
      question.run();
    }
    _showNextFailure();
  }

  /// One folder opens, so while a clone or creation runs [_mayOpenAdded] decides first; several are only listed.
  Future<void> _addFolders(List<String> paths, ProjectsPlacement placement) async {
    if (paths.length == 1 && _work.working && !await _mayOpenAdded(paths.single, placement)) {
      return;
    }
    await _addEach(paths, placement);
  }

  /// Whether the folder at [path] opens while a clone or creation runs: the leave sheet asks only about a folder that
  /// would open; any other one gets its offer or failure instead.
  Future<bool> _mayOpenAdded(String path, ProjectsPlacement placement) async {
    final ProjectOpenOutcome? notOpened;
    _checking++;
    try {
      notOpened = await _session.check(path);
    } finally {
      _checking--;
    }
    if (_disposed) {
      return false;
    }
    if (notOpened != null) {
      await _handle(notOpened, path, placement);
      return false;
    }
    return await _work.askProjectsOpen() && !_disposed;
  }

  /// Opens the one folder of [paths], or lists each.
  Future<void> _addEach(List<String> paths, ProjectsPlacement placement) async {
    final single = paths.length == 1;
    int? index = placement.index;
    final List<ProjectOpened>? batch = single ? null : <ProjectOpened>[];
    _batchOpened = batch;
    try {
      for (final path in paths) {
        if (!single && _registry.registered(path) != null) {
          _log.fine('$path is listed already');
          continue;
        }
        final ProjectsPlacement place = (group: placement.group, index: index);
        final ProjectOpenOutcome outcome = single
            ? await _session.open(path, group: place.group, index: place.index)
            : await _session.add(path, group: place.group, index: place.index);
        if (_disposed) {
          return;
        }
        if (await _handle(outcome, path, place) && index != null) {
          index++;
        }
      }
    } finally {
      if (identical(_batchOpened, batch)) {
        _batchOpened = null;
      }
    }
    if (batch != null && batch.isNotEmpty && !_disposed) {
      _endWith(batch.last);
    }
  }

  /// Acts on [outcome] for [path] at [placement]; [made] is the offer that ran it, [operation] its clone or creation.
  /// Answers whether [path] (or the repository around it) is now in the registry.
  Future<bool> _handle(
    ProjectOpenOutcome outcome,
    String path,
    ProjectsPlacement placement, {
    _OfferKind made = _OfferKind.open,
    ProjectsOperation? operation,
  }) async {
    switch (outcome) {
      case ProjectOpened():
        _opened(outcome, made: made, operation: operation);
        return true;
      case ProjectAdded(path: final String added):
        _selected = 'project:$added';
        if (!made.opens) {
          _dropFailuresOfMade(added);
        }
        notifyListeners();
        if (operation != null && identical(_madeAway?.operation, operation)) {
          _madeAway = (operation: operation, path: added);
          // The user may be back already.
          _openMadeAway();
        }
        return true;
      case ProjectNotARepo(kind: RepoKind.pathNotFound):
        _note(_strings.projectsPathMissing(path), const <String?>[], path: path, made: made, operation: operation);
        return false;
      case ProjectNotARepo(kind: RepoKind.git):
        return _ask(_Offer(_OfferKind.convert, path, placement));
      case ProjectNotARepo():
        return _ask(_Offer(_OfferKind.init, path, placement));
      case ProjectInsideRepo(:final String root, kind: RepoKind.git):
        return _ask(_Offer(_OfferKind.convert, root, placement, inside: path));
      case ProjectInsideRepo(:final String root):
        return _ask(_Offer(_OfferKind.enclosing, root, placement, inside: path));
      case ProjectOpenFailed():
        _noteFailed(outcome, path, placement, made: made, operation: operation);
        return false;
      case ProjectSwitchCancelled():
        return false;
      case ProjectRefused(:final String message):
        _note(
          made == _OfferKind.clone ? _strings.projectsCloneFailed : message,
          <String?>[if (made == _OfferKind.clone) message],
          path: path,
          made: made,
          operation: operation,
        );
        return false;
    }
  }

  /// A clone or creation made the project at [path]: a waiting failure about it is no longer true, and no repair has to
  /// open it.
  void _dropFailuresOfMade(String path) {
    _dropWaiting((failure) => failure.project == path);
    _dropRepairOf(path);
  }

  /// Notes the failure [failed] of the offer [made] for [path] at [placement]: jj's error with its hints and warnings
  /// below, and the config file that caused it; [operation] is its clone or creation.
  void _noteFailed(
    ProjectOpenFailed failed,
    String path,
    ProjectsPlacement placement, {
    required _OfferKind made,
    required ProjectsOperation? operation,
  }) {
    final ProjectOpenFailed(
      :String code,
      :String? context,
      :List<String> hints,
      :List<ZanshinWarning> warnings,
      :ConfigFault? configFault,
    ) = failed;
    final lines = <String?>[
      // Hints hang under jj's error: the code stands in for a missing context. jj's TOML message ends with a line
      // break, which would show as an empty line.
      context?.trimRight() ?? (hints.isEmpty ? null : code),
      ...hints,
      for (final ZanshinWarning warning in warnings) warning.message,
    ];
    final String? file = configFault?.path;
    final ConfigScope? scope = configFault?.scope;
    _note(
      switch (made) {
        _OfferKind.convert => _strings.projectsConversionFailed,
        _OfferKind.init => _strings.projectsInitFailed,
        _OfferKind.clone => _strings.projectsCloneFailed,
        _OfferKind.enclosing || _OfferKind.open => _strings.projectsOpenFailed(_nameOf(path)),
      },
      <String?>[
        ...lines,
        // jj's hint usually names the file already.
        if (file != null && !lines.any((line) => line?.contains(file) ?? false)) file,
      ],
      path: path,
      made: made,
      broken: file == null || scope == null
          ? null
          : (
              repair: (
                path: _session.projectKey(path),
                file: file,
                group: placement.group,
                index: placement.index,
                opens: made.opens,
              ),
              scope: scope,
            ),
      operation: operation,
    );
  }

  /// A project opened: it is selected, the failures it disproves and a pending repair go, and the window ends with it
  /// ([_endWith]) — at the end of a batch of dropped folders. [operation] is the clone or creation that made it.
  void _opened(ProjectOpened outcome, {required _OfferKind made, ProjectsOperation? operation}) {
    if (_session.current?.path case final String open) {
      _selected = 'project:$open';
      _dropFailedOpens(open);
      if (!made.opens) {
        _dropFailuresOfMade(open);
      }
    }
    _session.dropRepair();
    notifyListeners();
    final List<ProjectOpened>? batch = _batchOpened;
    if (batch != null) {
      batch.add(outcome);
    } else {
      _endWith(outcome, operation: operation);
    }
  }

  /// Has [ProjectsWindow.onOpened] hear the open [outcome], which ends the window, once the last failure and offer are
  /// gone. The window stays when the project is closed again, or while a clone or creation other than [operation], which
  /// made the project, runs: should it fail, its dialog and its form need the window, and should it open its project,
  /// that open ends the window.
  void _endWith(ProjectOpened outcome, {ProjectsOperation? operation}) {
    _waitingOpen = _session.repo == null || _work.workingBesides(operation)
        ? null
        : (opened: outcome, operation: operation);
    _showNextFailure();
  }

  /// Shows [offer]'s sheet once the offers before it are gone, and acts on what confirming it ran into; false when it
  /// was cancelled, or when one of them offers the same already and answers for both.
  Future<bool> _ask(_Offer offer) async {
    final String project = _session.projectKey(offer.path);
    if (_offers.any((earlier) => earlier.kind == offer.kind && _session.projectKey(earlier.path) == project)) {
      return false;
    }
    _offers.add(offer);
    notifyListeners();
    final ProjectOpenOutcome? outcome = await offer.result.future;
    if (outcome == null || _disposed) {
      return false;
    }
    final bool added = await _handle(
      outcome,
      offer.path,
      offer.placement,
      made: offer.kind,
      operation: offer.creation,
    );
    if (offer.creation case final ProjectsOperation creation) {
      _endWork(creation, outcome, offer.kind);
    }
    if (!_disposed) {
      _showNextFailure();
    }
    return added;
  }

  Future<void> _confirm(_Offer offer) async {
    if (!await _work.askProjectsOpen() || _disposed) {
      return;
    }
    offer.busy = true;
    final ProjectsPlacement place = offer.placement;
    if (offer.kind == _OfferKind.convert || offer.kind == _OfferKind.init) {
      _work.startWork(offer.creation = _creationOperation(offer.kind, offer.path, place));
    }
    notifyListeners();
    final ProjectOpenOutcome outcome = offer.creation == null
        ? await _session.open(offer.path, group: place.group, index: place.index)
        : await _create(offer.creation!, offer.kind, offer.path, place);
    if (_disposed) {
      if (offer.creation case final ProjectsOperation creation) {
        _endWork(creation, outcome, offer.kind);
      }
      return;
    }
    offer
      ..outcome = outcome
      ..busy = false
      ..closing = true;
    notifyListeners();
  }

  /// The creation [kind] (convert or init) of [path] at [placement], reported as [creation].
  Future<ProjectOpenOutcome> _create(
    ProjectsOperation creation,
    _OfferKind kind,
    String path,
    ProjectsPlacement placement,
  ) {
    final ValueGetter<bool> opens = _opensMade(creation);
    return kind == _OfferKind.convert
        ? _session.convert(path, group: placement.group, index: placement.index, opens: opens)
        : _session.initRepo(path, group: placement.group, index: placement.index, opens: opens);
  }

  /// Whether the project that [operation], a clone or creation, made may open now; else it is only listed.
  bool _mayOpenMade(ProjectsOperation operation) {
    final _Offer? offer = _offer;
    // Its open would close the window under the folder the user is adding or picking.
    final bool adding = _picking || _checking > 0 || (offer != null && !identical(offer.creation, operation));
    // The close or quit asked the open project's questions already; a switch would ask them again.
    final bool closing = _work.closesProject && _session.current != null;
    // Behind a failure the user has not answered yet, the project would switch unnoticed.
    return !_work.opening && !adding && !closing && _failures.isEmpty;
  }

  /// What the session asks before the project that [operation] makes opens: [_mayOpenMade], and at first whether the
  /// user is in this window. Else they work elsewhere, where its questions would interrupt them: it is only listed and
  /// opens when they come back. The session asks again after its questions, whose own windows took the key from this one.
  ValueGetter<bool> _opensMade(ProjectsOperation operation) {
    var asked = false;
    return () {
      if (!asked) {
        // Only the last one to end opens on the return, also when that one is only listed.
        _madeAway = null;
      }
      if (!_mayOpenMade(operation)) {
        return false;
      }
      if (!asked && !_key && _confirmationView == null) {
        _madeAway = (operation: operation, path: null);
        return false;
      }
      return asked = true;
    };
  }

  /// Opens the project made while the user was away ([_madeAway]), once they are back and nothing else stands on this
  /// window. The open asks again in its turn, as the user may have chosen another project, or left the window, until
  /// then; and after its questions, as [_opensMade] does.
  void _openMadeAway() {
    final ({ProjectsOperation operation, String? path})? made = _madeAway;
    if (made == null) {
      return;
    }
    final (:ProjectsOperation operation, :String? path) = made;
    bool mayOpen() =>
        _key &&
        identical(_madeAway?.operation, operation) &&
        _question == null &&
        !_work.onProjectsWindow &&
        _mayOpenMade(operation);
    if (path == null || !mayOpen()) {
      return;
    }
    final ProjectEntry? entry = _registry.entry(path);
    if (entry == null) {
      _madeAway = null;
      return;
    }
    var asked = false;
    unawaited(
      _openListed(
        entry,
        opens: () {
          if (asked) {
            // The questions about leaving the open project took the key from this window.
            return _mayOpenMade(operation);
          }
          if (!mayOpen()) {
            return false;
          }
          _madeAway = null;
          return asked = true;
        },
      ),
    );
  }

  /// The leave sheet's operation for the creation [kind] of [path] at [placement]: no Stop; its Retry creates again.
  ProjectsOperation _creationOperation(_OfferKind kind, String path, ProjectsPlacement placement) => ProjectsOperation(
    kind: ProjectsOperationKind.creation,
    folder: displayPath(path, _environment.home),
    retry: () => _disposed ? null : _createAgain(kind, path, placement),
  );

  /// The leave sheet's Retry of a failed creation: the same creation again, without its offer sheet.
  ProjectsOperation _createAgain(_OfferKind kind, String path, ProjectsPlacement placement) {
    final ProjectsOperation creation = _creationOperation(kind, path, placement);
    _work.startWork(creation);
    unawaited(_createFor(creation, kind, path, placement));
    return creation;
  }

  Future<void> _createFor(ProjectsOperation creation, _OfferKind kind, String path, ProjectsPlacement placement) async {
    final ProjectOpenOutcome outcome = await _create(creation, kind, path, placement);
    if (!_disposed) {
      await _handle(outcome, path, placement, made: kind, operation: creation);
    }
    _endWork(creation, outcome, kind);
  }

  void _cancel(_Offer offer) {
    offer.closing = true;
    notifyListeners();
  }

  void _closed(_Offer offer) {
    _offers.remove(offer);
    notifyListeners();
    offer.result.complete(offer.outcome);
    // After a confirm [_ask] goes on first: what it ran into may be a failure, and the open of an offer before this one
    // would close the window here without it, or be dropped for the creation, which has not ended yet.
    if (offer.outcome == null) {
      _showNextFailure();
    }
  }

  /// The folder picker over the window's view [viewId]; a failure that comes meanwhile waits until it is gone, and a
  /// clone or creation that succeeds meanwhile is only listed.
  Future<String?> _pickFolder(int viewId, {required String? initialDirectory, required String prompt}) async {
    _picking = true;
    try {
      return await _environment.chooseDirectory(viewId: viewId, initialDirectory: initialDirectory, prompt: prompt);
    } finally {
      _picking = false;
      if (!_disposed) {
        _showNextFailure();
      }
    }
  }

  /// Add folder: the folder picker over the window's view [viewId].
  Future<void> _chooseDirectory(int viewId) async {
    final String? path = await _pickFolder(
      viewId,
      initialDirectory: _lastParent,
      prompt: _strings.projectsAddPrompt,
    );
    if (path == null || _disposed) {
      return;
    }
    _lastParent = _parentOf(path);
    await addDirectory(path);
  }

  Future<void> _openEntry(ProjectEntry entry) async {
    if (await _work.askProjectsOpen()) {
      await _openListed(entry);
    }
  }

  /// Opens the listed project [entry], unless [opens] answers false in its turn.
  Future<void> _openListed(ProjectEntry entry, {ValueGetter<bool>? opens}) async {
    final ProjectOpenOutcome outcome = await _session.open(entry.path, opens: opens);
    if (!_disposed) {
      await _handle(outcome, entry.path, (group: entry.group, index: null));
    }
  }

  /// Puts the name field for a new group last in [parent] (expanded), ending a rename; [moving] is the row Move to
  /// group › New group… moves into it.
  void _startNewGroup({String? parent, ProjectsItem? moving}) {
    _search.clear();
    _renaming = null;
    if (parent != null) {
      _collapsed.remove(parent);
    }
    _newGroup = ProjectsNewGroupItem(parent, moving: moving);
    notifyListeners();
  }

  /// Creates the group; Move to group › New group…'s row then moves into it, first, and ends selected (Finder's New
  /// Folder with Selection); otherwise the group ends selected.
  Future<void> _commitNewGroup(String name) async {
    final ProjectsNewGroupItem? adding = _newGroup;
    if (adding == null) {
      return;
    }
    _newGroup = null;
    notifyListeners();
    final String id = await _registry.addGroup(name, parent: adding.parent);
    final ProjectsItem? moving = adding.moving;
    if (moving != null) {
      await _moveItem(moving, (group: id, index: 0));
    } else if (!_disposed) {
      _selected = 'group:$id';
      notifyListeners();
    }
  }

  /// Moves [item] to [placement] (the end of its group without an index) and selects it, expanding the group it lands
  /// in and that group's parents (Story 11.15 item 7; DS ProjectRow.prompt.md:11 "it expands").
  Future<void> _moveItem(ProjectsItem item, ProjectsPlacement placement) async {
    if (item is ProjectsNewGroupItem) {
      return;
    }
    if (!_disposed) {
      _selected = item.id;
      final visited = <String>{};
      for (String? at = placement.group; at != null && visited.add(at); at = _registry.group(at)?.parent) {
        _collapsed.remove(at);
      }
      notifyListeners();
    }
    switch (item) {
      case ProjectsProjectItem(:final ProjectEntry entry):
        await _registry.move(entry.path, group: placement.group, index: placement.index ?? _end);
      case ProjectsGroupItem(:final ProjectGroup group):
        await _registry.moveGroup(group.id, parent: placement.group, index: placement.index ?? _end);
      case ProjectsNewGroupItem():
        break;
    }
  }

  /// Delete group: what it holds takes its place; the selection clears (Story 11.15 item 5).
  void _deleteGroup(String id) {
    _selected = null;
    _collapsed.remove(id);
    if (_renaming == id) {
      _renaming = null;
    }
    notifyListeners();
    unawaited(_registry.deleteGroup(id));
  }

  void _urlChanged(String url) {
    if (_destinationEdited) {
      return;
    }
    _cloneDestination.text = _destinationIn(_lastParent ?? _environment.home);
  }

  void _urlEdited(String url) {
    _urlChanged(url);
    notifyListeners();
  }

  void _destinationTyped(String _) {
    _destinationEdited = true;
    notifyListeners();
  }

  /// The clone's destination in [parent]: the folder the CLI names after the URL, or empty while the URL names none
  /// (the CLI refuses then, "No destination specified and wasn't able to guess it"), so the form waits for one.
  String _destinationIn(String parent) {
    final String? name = cloneDestinationFor(_cloneUrl.text.trim());
    if (name == null || name.isEmpty) {
      return '';
    }
    return parent.endsWith('/') ? '$parent$name' : '$parent/$name';
  }

  /// Choose…: the folder picker over the window's view [viewId].
  Future<void> _chooseCloneParent(int viewId) async {
    final String? parent = await _pickFolder(
      viewId,
      initialDirectory: _lastParent ?? _environment.home,
      prompt: _strings.cloneChoosePrompt,
    );
    if (parent == null || _disposed) {
      return;
    }
    _lastParent = parent;
    _cloneDestination.text = _destinationIn(parent);
    notifyListeners();
  }

  void _closeCloneForm() {
    _cloneOpen = false;
    _destinationEdited = false;
    _cloneUrl.clear();
    _cloneDestination.clear();
    notifyListeners();
  }

  Future<void> _submitClone() async {
    final String url = _cloneUrl.text.trim();
    final String destination = _destination;
    if (url.isEmpty || destination.isEmpty || _cloneBusy) {
      return;
    }
    await _startClone(url, destination, _targetGroup).done;
  }

  /// Starts the clone of [url] into [destination] in [group] and reports it to the leave sheet: its progress, its Stop
  /// (the form's Cancel), its Retry (the same clone again) and its end. Answers its operation and when it is through.
  ({ProjectsOperation operation, Future<void> done}) _startClone(String url, String destination, String? group) {
    final ticket = CloneTicket();
    final operation = ProjectsOperation(
      kind: ProjectsOperationKind.clone,
      url: url,
      folder: displayPath(destination, _environment.home),
      stop: () => unawaited(ticket.cancel()),
      retry: () => _disposed || _cloneBusy ? null : _startClone(url, destination, group).operation,
    );
    _cloneTicket = ticket;
    ticket.addListener(() {
      operation.progress = ticket.progress;
      _work.workChanged();
    });
    _work.startWork(operation);
    notifyListeners();
    return (operation: operation, done: _clone(operation, ticket, url, destination, group));
  }

  Future<void> _clone(
    ProjectsOperation operation,
    CloneTicket ticket,
    String url,
    String destination,
    String? group,
  ) async {
    final ProjectOpenOutcome outcome = await _session.clone(
      url: url,
      destination: destination,
      group: group,
      ticket: ticket,
      opens: _opensMade(operation),
    );
    if (_disposed) {
      _endWork(operation, outcome, _OfferKind.clone);
      return;
    }
    _cloneTicket = null;
    notifyListeners();
    // Also after a clone that was only listed: its folder is there, so the same clone again would be refused.
    if (outcome is ProjectOpened || outcome is ProjectAdded) {
      _closeCloneForm();
    }
    await _handle(
      outcome,
      destination,
      (group: group, index: null),
      made: _OfferKind.clone,
      operation: operation,
    );
    _endWork(operation, outcome, _OfferKind.clone);
  }
}

/// How [outcome] failed a clone or creation, for the leave sheet: jj's error (its code when it has no text) and hints, or
/// the refusal; null for an open, a listing or a cancel.
SyncFailure? _leaveFailure(ProjectOpenOutcome outcome) => switch (outcome) {
  ProjectOpenFailed(:final String code, :final String? context, :final List<String> hints) => (
    reason: jjTextWithHints(context ?? code, hints),
    recorded: false,
  ),
  ProjectRefused(:final String message) => (reason: message, recorded: false),
  _ => null,
};

String _nameOf(String path) {
  final List<String> segments = path.split('/').where((segment) => segment.isNotEmpty).toList();
  return segments.isEmpty ? path : segments.last;
}

String _parentOf(String path) {
  final int cut = path.lastIndexOf('/');
  return cut <= 0 ? '/' : path.substring(0, cut); // change-id-ignore: a path
}

/// The group [item] sits in now; null for the top level.
String? _parentOfItem(ProjectsItem item) => switch (item) {
  ProjectsProjectItem(:final ProjectEntry entry) => entry.group,
  ProjectsGroupItem(:final ProjectGroup group) => group.parent,
  ProjectsNewGroupItem() => null,
};

/// The whole content: the scaffold with its header, body and sidebar, and a failure, offer or question sheet over it. A
/// Finder drag over it shows the drop hint, and a drop adds the folders.
class _Content extends StatelessWidget {
  const _Content({required this.controller});

  final ProjectsWindowController controller;

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: 'projects-window',
    container: true,
    explicitChildNodes: true,
    child: KeyedSubtree(
      key: const ValueKey<String>('projects-window'),
      child: FolderDropTarget(
        onDragUpdate: controller._dragUpdate,
        onDragExit: controller._dragExit,
        onDrop: controller._dropped,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bool narrow = constraints.maxWidth < ProjectsWindow.narrowWidth;
            final _Offer? offer = controller._offer;
            return Stack(
              children: <Widget>[
                Positioned.fill(
                  child: _ContentScaffold(controller: controller, narrow: narrow),
                ),
                // An offer that comes while a failure shows waits for it.
                if (controller._shownFailure case final _Failure failure)
                  Positioned.fill(
                    // Each failure plays its own entrance.
                    key: ObjectKey(failure),
                    child: _FailureSheet(controller: controller, failure: failure),
                  )
                else ...<Widget>[
                  if (offer != null)
                    Positioned.fill(
                      // Each offer has a sheet of its own: the next one must not take over the scroll position and
                      // the focus of the one that left.
                      key: ObjectKey(offer),
                      child: _OfferSheet(controller: controller, offer: offer),
                    ),
                  if (controller._question case final _Question question)
                    Positioned.fill(
                      child: _QuestionSheet(controller: controller, question: question),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    ),
  );
}

/// The window scaffold with its header ([narrow] at a narrow width), body and sidebar, in that focus order.
class _ContentScaffold extends StatelessWidget {
  const _ContentScaffold({required this.controller, required this.narrow});

  final ProjectsWindowController controller;
  final bool narrow;

  @override
  Widget build(BuildContext context) => FocusTraversalGroup(
    // Every group carries an order: the policy puts unordered members after the ordered ones.
    policy: OrderedTraversalPolicy(),
    child: ZsWindowScaffold(
      title: context.l10n.projectsTitle,
      header: <Widget>[
        FocusTraversalOrder(
          order: const NumericFocusOrder(1),
          child: FocusTraversalGroup(
            child: _Header(controller: controller, narrow: narrow),
          ),
        ),
      ],
      body: FocusTraversalOrder(
        order: const NumericFocusOrder(2),
        child: FocusTraversalGroup(child: _Main(controller: controller)),
      ),
      sidebar: FocusTraversalOrder(
        order: const NumericFocusOrder(3),
        child: FocusTraversalGroup(
          child: _Sidebar(controller: controller, windows: AppWindowActionsScope.maybeOf(context)),
        ),
      ),
    ),
  );
}

/// The sidebar's column; [ZsWindowScaffold] draws its hairline and its empty top. Settings… and Set identity… open
/// Settings through the window's [windows]; without them Settings… is disabled and Set identity… left out.
class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.controller, required this.windows});

  final ProjectsWindowController controller;
  final AppWindowActions? windows;

  @override
  Widget build(BuildContext context) {
    final AppWindowActions? windows = this.windows;
    final AppLocalizations strings = context.l10n;
    return SizedBox(
      width: ProjectsWindow.sidebarWidth,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _Brand(version: controller._version, jjLibVersion: controller._jjLibVersion),
          Padding(
            // `.zk-side-nav{padding:0 10px;gap:1px}` (DS ui_kits/desktop/kit.css:194).
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 1,
              children: <Widget>[
                _NavRow(icon: ZI.folderOpen, label: strings.projectsTitle, current: true),
                // The Settings… row's tooltip (DS ui_kits/desktop/dialogs.jsx:39).
                ZsTooltip(
                  message: strings.projectsSettingsTooltip,
                  child: _NavRow(
                    icon: ZI.settings,
                    label: strings.settingsEllipsis,
                    onPressed: windows == null ? null : () => unawaited(windows.openSettings()),
                    identifier: 'projects-settings',
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          if (controller._identity case final JjIdentity identity)
            _IdentityFooter(
              identity: identity,
              onSettings: windows == null
                  ? null
                  : () => unawaited(windows.openSettings(target: SettingsTarget.general)),
            ),
        ],
      ),
    );
  }
}

/// The body under the header: the clone form, the tree and the drop hint.
class _Main extends StatelessWidget {
  const _Main({required this.controller});

  final ProjectsWindowController controller;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final ProjectRegistry registry = controller._registry;
    final ProjectSession session = controller._session;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (controller._cloneOpen) _CloneForm(controller: controller),
        Expanded(
          child: ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[registry, session]),
            builder: (context, _) => ProjectsTree(
              key: controller._tree,
              projects: registry.value,
              openPath: session.current?.path,
              query: controller._search.text,
              collapsed: controller._collapsed,
              selected: controller._selected,
              newGroup: controller._newGroup,
              renaming: controller._renaming,
              home: controller._environment.home,
              now: controller._now,
              host: controller,
            ),
          ),
        ),
        if (controller._outerDrop || controller._rowDrop) _DropHint(colors: colors),
      ],
    );
  }
}

/// The header's controls, 12 apart; [ZsWindowScaffold] puts them after the title and centres them on the
/// traffic-light block's line.
class _Header extends StatelessWidget {
  const _Header({required this.controller, required this.narrow});

  final ProjectsWindowController controller;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: <Widget>[
        SizedBox(
          width: narrow ? ProjectsWindow.searchNarrowWidth : ProjectsWindow.searchWidth,
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            includeSemantics: false,
            onKeyEvent: controller._searchKey,
            child: ZsSearchField(
              controller: controller._search,
              focusNode: controller._searchFocus,
              placeholder: strings.projectsSearchPlaceholder,
              identifier: 'projects-search',
              onChanged: controller._searchChanged,
            ),
          ),
        ),
        ZsButton(
          label: strings.projectsAddDirectory,
          variant: ZsButtonVariant.primary,
          size: ZsButtonSize.md,
          icon: ZI.plus,
          identifier: 'projects-add-directory',
          onPressed: () => unawaited(controller._chooseDirectory(View.of(context).viewId)),
        ),
        ZsButton(
          label: strings.projectsClone,
          size: ZsButtonSize.md,
          icon: ZI.cloud,
          iconOnly: narrow,
          identifier: 'projects-clone',
          // While a clone runs its form stays as it is.
          onPressed: controller._cloneBusy ? null : controller._toggleCloneForm,
        ),
        ZsButton(
          label: strings.projectsNewGroup,
          variant: ZsButtonVariant.ghost,
          size: ZsButtonSize.md,
          icon: ZI.folderPlus,
          iconOnly: true,
          identifier: 'projects-new-group',
          onPressed: () => controller._startNewGroup(parent: controller._newGroupParent),
        ),
      ],
    );
  }
}

/// The inline clone form under the header: the URL, the destination, Choose…, Cancel, Clone and, while a clone runs,
/// its progress.
class _CloneForm extends StatelessWidget {
  const _CloneForm({required this.controller});

  final ProjectsWindowController controller;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final AppLocalizations strings = context.l10n;
    final bool busy = controller._cloneBusy;
    final bool ready =
        controller._cloneUrl.text.trim().isNotEmpty && controller._cloneDestination.text.trim().isNotEmpty;
    // Clone is the form's default button: ↩ runs it from the fields and from a focused Choose… or Cancel alike, and does
    // nothing while it is off or busy.
    return ZsDefaultButtonScope(
      onDefault: ready && !busy ? () => unawaited(controller._submitClone()) : null,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.flBorder)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: <Widget>[
              ZsTextField(
                controller: controller._cloneUrl,
                focusNode: controller._cloneUrlFocus,
                placeholder: strings.cloneUrl,
                label: strings.cloneUrl,
                enabled: !busy,
                identifier: 'projects-clone-url',
                onChanged: controller._urlEdited,
                onSubmitted: (_) => unawaited(controller._submitClone()),
              ),
              _CloneDestinationRow(controller: controller, busy: busy, ready: ready),
              if (controller._cloneTicket case final CloneTicket ticket)
                ListenableBuilder(
                  listenable: ticket,
                  builder: (context, _) => LayoutBuilder(
                    builder: (context, constraints) => ZsProgressBar(
                      value: ticket.progress,
                      width: constraints.maxWidth,
                      label: context.l10n.cloneProgress,
                      identifier: 'projects-clone-progress',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The clone form's second row: the destination, Choose…, Cancel and Clone, which runs when the form is [ready];
/// while a clone is [busy] the fields and Choose… are disabled.
class _CloneDestinationRow extends StatelessWidget {
  const _CloneDestinationRow({required this.controller, required this.busy, required this.ready});

  final ProjectsWindowController controller;
  final bool busy;
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return Row(
      spacing: 8,
      children: <Widget>[
        Expanded(
          child: ZsTextField(
            controller: controller._cloneDestination,
            mono: true,
            placeholder: strings.cloneDestination,
            label: strings.cloneDestination,
            enabled: !busy,
            identifier: 'projects-clone-destination',
            onChanged: controller._destinationTyped,
            onSubmitted: (_) => unawaited(controller._submitClone()),
          ),
        ),
        ZsButton(
          label: strings.cloneChoose,
          size: ZsButtonSize.md,
          identifier: 'projects-clone-choose',
          onPressed: busy ? null : () => unawaited(controller._chooseCloneParent(View.of(context).viewId)),
        ),
        _CloneCancelButton(controller: controller),
        ZsTooltip(
          message: strings.tipClone,
          cmd: controller._cloneCommand,
          child: ZsButton(
            label: strings.cloneSubmit,
            variant: ZsButtonVariant.primary,
            size: ZsButtonSize.md,
            busy: busy,
            identifier: 'projects-clone-submit',
            onPressed: ready ? () => unawaited(controller._submitClone()) : null,
          ),
        ),
      ],
    );
  }
}

/// The clone form's Cancel: it closes the form, or stops the running clone and greys once that is cancelled.
class _CloneCancelButton extends StatelessWidget {
  const _CloneCancelButton({required this.controller});

  final ProjectsWindowController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // The ticket's cancel greys it.
    listenable: controller._cloneTicket ?? Listenable.merge(const <Listenable>[]),
    builder: (context, _) => ZsButton(
      label: context.l10n.cloneCancel,
      size: ZsButtonSize.md,
      identifier: 'projects-clone-cancel',
      // While the clone runs, Cancel stops it; it then ends without a failure.
      onPressed: switch (controller._cloneTicket) {
        null => controller._closeCloneForm,
        final CloneTicket ticket => ticket.cancelled ? null : () => unawaited(ticket.cancel()),
      },
    ),
  );
}

/// [offer]'s sheet: what it creates or adds, the exact command, Cancel and its confirm.
class _OfferSheet extends StatelessWidget {
  const _OfferSheet({required this.controller, required this.offer});

  final ProjectsWindowController controller;
  final _Offer offer;

  @override
  Widget build(BuildContext context) {
    final String name = _nameOf(offer.path);
    const TextStyle mono = ZsType.id;
    final String home = controller._environment.home;
    // The body names the folder as the tree does (`~` for home); the well shows the command with the full path.
    String shown(String path) => displayPath(path, home);
    final AppLocalizations strings = context.l10n;
    // The message with its paths as slots: slot 0 the path, slot 1 the folder inside it.
    final pathSpans = <InlineSpan>[
      TextSpan(text: shown(offer.path), style: mono),
      TextSpan(text: shown(offer.inside ?? offer.path), style: mono),
    ];
    final (String title, String confirm, String? cmd, List<InlineSpan> body) = switch (offer.kind) {
      _OfferKind.convert => (
        strings.convertTitle(name),
        strings.convertConfirm,
        'jj git init --colocate ${shellQuote(offer.path)}', // l10n-ignore: the jj command
        slotSpans(
          offer.inside == null ? strings.convertBody(slot(0)) : strings.convertBodyInside(slot(1), slot(0)),
          pathSpans,
        ),
      ),
      _OfferKind.init => (
        strings.initTitle(name),
        strings.initConfirm,
        'jj git init --no-colocate ${shellQuote(offer.path)}', // l10n-ignore: the jj command
        slotSpans(strings.initBody(slot(0)), pathSpans),
      ),
      _ => (
        strings.enclosingTitle(name),
        strings.enclosingConfirm,
        null,
        slotSpans(strings.enclosingBody(slot(1), slot(0)), pathSpans),
      ),
    };
    return ZsConfirmDialog(
      title: title,
      confirmLabel: confirm,
      tone: ZsConfirmTone.standard,
      cmd: cmd,
      body: Text.rich(TextSpan(children: body)),
      busy: offer.busy,
      closing: offer.closing,
      onConfirm: () => unawaited(controller._confirm(offer)),
      onCancel: () => controller._cancel(offer),
      onClosed: () => controller._closed(offer),
      identifier: 'projects-offer',
    );
  }
}

/// [question]'s confirmation sheet; the edit runs once the sheet is gone.
class _QuestionSheet extends StatelessWidget {
  const _QuestionSheet({required this.controller, required this.question});

  final ProjectsWindowController controller;
  final _Question question;

  @override
  Widget build(BuildContext context) => ZsConfirmDialog(
    title: question.title,
    confirmLabel: question.confirm,
    body: Text.rich(question.body),
    closing: question.closing,
    onConfirm: () => controller._confirmQuestion(question),
    onCancel: () => controller._cancelQuestion(question),
    onClosed: () => controller._questionClosed(question),
    identifier: 'projects-question',
  );
}

/// [failure]'s dialog: its title and jj's lines, verbatim. With a config file that Settings can edit it has Cancel and
/// "Open config file"; without one, or without window actions in scope, only OK. The lines are a live region: the
/// dialog's name is only the title, and VoiceOver must also speak the reason.
class _FailureSheet extends StatelessWidget {
  const _FailureSheet({required this.controller, required this.failure});

  final ProjectsWindowController controller;
  final _Failure failure;

  @override
  Widget build(BuildContext context) {
    final AppWindowActions? windows = AppWindowActionsScope.maybeOf(context);
    final bool leadsToFile = failure.broken != null && windows != null;
    final AppLocalizations strings = context.l10n;
    final TextStyle style = ZsType.secondary.copyWith(
      fontSize: ZsType.fsControl,
      color: ZsColors.of(context).textMuted,
    );
    return ZsConfirmDialog(
      title: failure.title,
      confirmLabel: leadsToFile ? strings.openConfigFile : null,
      cancelLabel: leadsToFile ? null : strings.projectsFailureOk,
      tone: ZsConfirmTone.standard,
      body: failure.lines.isEmpty
          ? null
          : Semantics(
              container: true,
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: <Widget>[for (final String line in failure.lines) JjMessageText(line, style: style)],
              ),
            ),
      closing: failure.closing,
      onConfirm: leadsToFile ? () => controller._chooseConfigFile(failure) : null,
      onCancel: () => controller._dismissFailure(failure),
      onClosed: () => controller._failureClosed(failure, windows),
      identifier: 'projects-failure',
    );
  }
}

/// The sidebar's brand block (DS ui_kits/desktop/kit.css:192-194): padding 6 14 12, gap 9 — the 32 px Nami chip,
/// "Zanshin" (`--fs-lg` 600, tracked .02em) and the version lines (mono `--fs-xs` `--text-dim`, one line each, 1
/// apart): the app's [version], then "jj-lib ‹version›" for [jjLibVersion] — a line of its own, as both would not fit
/// one 131 px line (Claude's proposal). A null version leaves its line out.
class _Brand extends StatelessWidget {
  const _Brand({required this.version, required this.jjLibVersion});

  final String? version;
  final String? jjLibVersion;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String? version = this.version;
    final String? jjLibVersion = this.jjLibVersion;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
      child: Row(
        spacing: 9,
        children: <Widget>[
          const ZsNamiMark(size: 32, chip: true),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 1,
              children: <Widget>[
                Text(
                  'Zanshin', // l10n-ignore: the product name
                  style: ZsType.panelTitle.copyWith(letterSpacing: .02 * ZsType.fsLg, color: colors.text),
                ),
                if (version != null) _VersionLine(text: version),
                if (jjLibVersion != null) _VersionLine(text: context.l10n.jjLibVersion(jjLibVersion)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One of the brand block's version lines: mono `--fs-xs` `--text-dim`, one line, ellipsized.
class _VersionLine extends StatelessWidget {
  const _VersionLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.ellipsis,
    style: ZsType.id.copyWith(fontSize: ZsType.fsXs, color: ZsColors.of(context).textDim),
  );
}

/// A sidebar navigation row (DS components/surfaces/surfaces.css:33-39): 30 high, padding 0 9, radius `--radius-btn`,
/// gap 8, `--fs-control` in `--text-muted` with the md icon in `--text-dim`; hover `--fl-hover`, pressed `--fl-on`,
/// both turning the text `--text`; the [current] row `--fl-on` in `--text`, no control (the section shown).
class _NavRow extends StatelessWidget {
  const _NavRow({required this.icon, required this.label, this.current = false, this.onPressed, this.identifier});

  final String icon;
  final String label;
  final bool current;
  final VoidCallback? onPressed;
  final String? identifier;

  @override
  Widget build(BuildContext context) {
    if (current) {
      return Semantics(
        selected: true,
        label: label,
        child: ExcludeSemantics(
          child: _NavFace(icon: icon, label: label, current: current, hovered: false, pressed: false),
        ),
      );
    }
    return ZsControlCore(
      identifier: identifier,
      onActivate: onPressed,
      enabled: onPressed != null,
      semantics: SemanticsProperties(button: true, label: label),
      ring: ZsRingPlacement.inside,
      ringRadius: ZsMetrics.of(context).radiusBtn,
      builder: (context, status) =>
          _NavFace(icon: icon, label: label, current: current, hovered: status.hovered, pressed: status.pressed),
    );
  }
}

/// A navigation row's face in its [hovered] and [pressed] state: the fill fading to its state, the icon and the label.
class _NavFace extends StatelessWidget {
  const _NavFace({
    required this.icon,
    required this.label,
    required this.current,
    required this.hovered,
    required this.pressed,
  });

  final String icon;
  final String label;
  final bool current;
  final bool hovered;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    final Color fill = current
        ? colors.flOn
        : (pressed ? colors.flOn : (hovered ? colors.flHover : const Color(0x00000000)));
    final bool lit = current || hovered || pressed;
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: fill),
      duration: pressed ? motion.durInstant : motion.durHover,
      curve: motion.easeState,
      builder: (context, color, child) => DecoratedBox(
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(metrics.radiusBtn)),
        child: child,
      ),
      child: SizedBox(
        // `.zs-dialog-navitem` at the density (DS density.css .zs-dialog-navitem).
        height: metrics.controlMd + metrics.rowStep,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9),
          child: Row(
            spacing: 8,
            children: <Widget>[
              ZanshinIcon(icon, size: ZsIconSize.md, color: colors.textDim),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: ZsType.secondary.copyWith(
                    fontSize: ZsType.fsControl,
                    height: 1.2,
                    color: lit ? colors.text : colors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The identity footer (DS ui_kits/desktop/kit.css:195-200, its "Signed in" block): a `--fl-border` hairline above,
/// padding 10 14 14, the caps label "Identity" 6 above the avatar (24, `--fl-on`, the initial in `--fs-sm` 600) with the
/// name (`--fs-id` `--text-muted`) over the email (mono `--fs-xs` `--text-dim`); without a full identity the CLI's
/// phrase and, with [onSettings], "Set identity…".
class _IdentityFooter extends StatelessWidget {
  const _IdentityFooter({required this.identity, required this.onSettings});

  final JjIdentity identity;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String? missing = identity.missingPhrase;
    final String? name = identity.name;
    final String? email = identity.email;
    final AppLocalizations strings = context.l10n;
    final TextStyle text = ZsType.meta.copyWith(fontSize: ZsType.fsId, color: colors.textMuted);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.flBorder)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
        child: Semantics(
          identifier: 'projects-identity',
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: <Widget>[
              Text(ZsType.caps(strings.identityCaption), style: ZsType.capsLabel.copyWith(color: colors.textDim)),
              if (missing == null && name != null && email != null)
                _IdentityRow(name: name, email: email, text: text)
              else ...<Widget>[
                Text(missing ?? '', style: text),
                if (onSettings case final VoidCallback open)
                  ZsLink(label: strings.setIdentity, onPressed: open, identifier: 'projects-identity-settings'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The identity's avatar (24, `--fl-on`, [name]'s initial) with [name] in [text] over [email].
class _IdentityRow extends StatelessWidget {
  const _IdentityRow({required this.name, required this.email, required this.text});

  final String name;
  final String email;
  final TextStyle text;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Row(
      spacing: 8,
      children: <Widget>[
        ExcludeSemantics(
          child: DecoratedBox(
            decoration: BoxDecoration(color: colors.flOn, shape: BoxShape.circle),
            child: SizedBox.square(
              dimension: 24,
              child: Center(
                child: Text(
                  name.characters.first.toUpperCase(),
                  style: ZsType.meta.copyWith(
                    fontWeight: FontWeight.w600,
                    fontVariations: const <FontVariation>[FontVariation.weight(600)],
                    color: colors.text,
                  ),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 1,
            children: <Widget>[
              Text(name, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: text),
              Text(
                email,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: ZsType.id.copyWith(fontSize: ZsType.fsXs, color: colors.textDim),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The drop hint, shown only during a Finder drag (the floating export's `.home-drop-hint.active`, app.css:2345-2362;
/// its `download` glyph retired for `fetch`): margin 0 12 12, padding 9 12, gap 7, `--fs-id`, a 1 px line — in the
/// live accent copies, since a Finder drop lands in a window that is not key.
class _DropHint extends StatelessWidget {
  const _DropHint({required this.colors});

  final ZsColors colors;

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: 'projects-drop-hint',
    container: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: colors.accentLiveLine),
          borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusSm),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 7,
            children: <Widget>[
              ZanshinIcon(ZI.fetch, size: ZsIconSize.md, color: colors.accentLiveText),
              Text(
                context.l10n.dropToAddDirectory,
                style: ZsType.meta.copyWith(fontSize: ZsType.fsId, color: colors.accentLiveText),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
