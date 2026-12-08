// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:inject_annotation/inject_annotation.dart';

import '../window/app_window_actions.dart';

/// Which tab and page the Settings window shows (Stories 11.7, 11.19), one for the app and in memory only, so the tab
/// survives a close (the pages do not).
///
/// - The Project tab exists only while a project is open: without one it is disabled and General shows; a project
///   closing while Project shows switches to General.
/// - Each tab keeps its own page. Immutable commits stays with the Project tab: General hides it, Project shows it
///   again. A config page closes when it is left (its draft lives in the page), so coming back shows the tab.
/// - General's config page shows the user's file, or the file of a project that need not be open ([projectFile]). Another
///   file is another page.
/// - Leaving a config page with edits ([editing]) — back, the other tab, an entry point that switches — asks
///   [confirmDiscard] first and only goes on when it answers true.
@inject
@singleton
class SettingsWindowState extends ChangeNotifier {
  final _pages = <SettingsTab, SettingsPage>{};
  SettingsTab _tab = SettingsTab.general;
  ProjectConfigFile? _projectFile;
  var _projectOpen = false;

  /// Whether the shown config page holds edits; the page reports it.
  var editing = false;

  /// Asks whether the shown config page's edits may go (the window's Discard sheet); true lets them go. Null while no
  /// window shows the state.
  AsyncValueGetter<bool>? confirmDiscard;

  /// The tab shown.
  SettingsTab get tab => _tab;

  /// The page shown in the shown tab, or none.
  SettingsPage? get page => _pages[_tab];

  /// The project's file General's config page shows ([showProjectFile]); null when it shows the user's file, or on any
  /// other page.
  ProjectConfigFile? get projectFile => _projectFile;

  /// Whether a project is open (the Project tab is enabled).
  bool get projectOpen => _projectOpen;

  /// Whether leaving the shown page asks first: a config page with edits.
  bool get asksBeforeLeaving => page == SettingsPage.configFile && editing && confirmDiscard != null;

  /// The open project changed: without one, General shows.
  set projectOpen(bool open) {
    if (open == _projectOpen) {
      return;
    }
    _projectOpen = open;
    if (!open) {
      if (_tab == SettingsTab.project) {
        editing = false;
      }
      _tab = SettingsTab.general;
      _pages.remove(SettingsTab.project);
    }
    notifyListeners();
  }

  /// Whether the shown page may be left: true at once without edits, else [confirmDiscard]'s answer.
  Future<bool> mayLeave() async {
    final AsyncValueGetter<bool>? confirm = confirmDiscard;
    if (!asksBeforeLeaving || confirm == null) {
      return true;
    }
    return confirm();
  }

  /// Switches to [tab] (the tabs); Project only while a project is open.
  void selectTab(SettingsTab tab) {
    if (tab == _tab || (tab == SettingsTab.project && !_projectOpen)) {
      return;
    }
    _leave(() => _go(tab, _pages[tab]));
  }

  /// Switches to [target] (an entry point naming one); without a project, General shows.
  void show(SettingsTarget target) {
    final (SettingsTab tab, SettingsPage? page) = switch (target) {
      SettingsTarget.project when _projectOpen => (SettingsTab.project, null),
      SettingsTarget.immutableCommits when _projectOpen => (SettingsTab.project, SettingsPage.immutableCommits),
      SettingsTarget.projectConfigFile when _projectOpen => (SettingsTab.project, SettingsPage.configFile),
      SettingsTarget.userConfigFile => (SettingsTab.general, SettingsPage.configFile),
      _ => (SettingsTab.general, _pages[SettingsTab.general]),
    };
    // General names no page, so it stays on a project's file; the user's file is another one.
    final bool stays = target != SettingsTarget.userConfigFile || _projectFile == null;
    if (tab == _tab && page == this.page && stays) {
      notifyListeners();
      return;
    }
    _leave(() => _go(tab, page));
  }

  /// Switches to the config page of [file], a project's file, whatever project is open.
  void showProjectFile(ProjectConfigFile file) {
    if (file == _projectFile) {
      notifyListeners();
      return;
    }
    _leave(() => _go(SettingsTab.general, SettingsPage.configFile, projectFile: file));
  }

  /// Opens [page]: a config page in the shown tab, Immutable commits in the Project tab.
  void openPage(SettingsPage page) {
    switch (page) {
      case SettingsPage.immutableCommits when _projectOpen:
        _go(SettingsTab.project, page);
      case SettingsPage.configFile:
        editing = false;
        _go(_tab, page);
      case SettingsPage.immutableCommits:
        break;
    }
  }

  /// Back from the page to its tab.
  void closePage() {
    if (page == null) {
      return;
    }
    _leave(() => _go(_tab, null));
  }

  /// The window closed (it asked first): the tab stays for the next opening, the pages go.
  void windowClosed() {
    _pages.clear();
    _projectFile = null;
    editing = false;
    notifyListeners();
  }

  /// Runs [change] now, or — leaving a config page with edits — once [confirmDiscard] let the edits go.
  void _leave(VoidCallback change) {
    if (!asksBeforeLeaving) {
      change();
      return;
    }
    unawaited(
      mayLeave().then((leave) {
        if (leave) {
          change();
        }
      }),
    );
  }

  /// Shows [tab] with [page], a config page with [projectFile] when given; a config page that is left closes.
  void _go(SettingsTab tab, SettingsPage? page, {ProjectConfigFile? projectFile}) {
    if (this.page == SettingsPage.configFile &&
        (tab != _tab || page != SettingsPage.configFile || projectFile != _projectFile)) {
      _pages.remove(_tab);
      editing = false;
    }
    _projectFile = projectFile;
    _tab = tab;
    if (page == null) {
      _pages.remove(tab);
    } else {
      _pages[tab] = page;
    }
    notifyListeners();
  }
}

/// A tab of the Settings window.
enum SettingsTab {
  /// For Zanshin on this Mac, and the user's jj config.
  general,

  /// For the open project only.
  project,
}

/// A page inside a tab.
enum SettingsPage {
  /// Immutable commits (`revset-aliases."immutable_heads()"`), in the Project tab.
  immutableCommits,

  /// The tab's config file as text (`jj config edit`), in either tab; in General also a project's file
  /// ([SettingsWindowState.projectFile]).
  configFile,
}
