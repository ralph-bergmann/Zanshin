// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:zanshin_core/zanshin_core.dart' show RepoHandleClosedError, ZanshinFfiException;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../projects/project_capsule.dart';
import '../projects/project_repos.dart' show ProjectRepo;
import '../projects/project_session.dart';
import '../shell/shell_toasts.dart';
import 'open_report_toast.dart';

/// The project window page's own state: it refreshes [_session] each time the window turns active again, shows the
/// session's creation reports as toasts and owns the project capsule's menu. It never notifies; the page only calls
/// into it.
@inject
class HomePageViewModel extends ChangeNotifier {
  /// The page's state over the open project.
  HomePageViewModel(this._session);

  final ProjectSession _session;

  /// The project capsule's menu, kept across project switches as the capsule is.
  final capsuleMenu = ProjectCapsuleMenu();

  /// The report toasts that may still show, with the repository each is about.
  final _reported = <(ShellToastEntry, ProjectRepo?)>[];

  /// The window's toast queue, while the reports show in it.
  ShellToasts? _toasts;

  /// Whether the window was inactive at the last report; null before the first.
  bool? _inactive;

  var _disposed = false;

  /// Takes the window's key status ([ZsAppearance.inactive]): a turn from inactive to active refreshes what other apps
  /// changed in the working copy meanwhile.
  void windowInactive({required bool inactive}) {
    if (_inactive == true && !inactive) {
      _session.refresh();
    }
    _inactive = inactive;
  }

  /// Shows the session's creation report in [toasts] — now and whenever one arrives — and takes it (Story 10.23, I2):
  /// "Opened ‹name›" with each warning as a warn clause, every line in the tooltip, no Undo.
  void showOpenReports(ShellToasts toasts) {
    if (_toasts == null) {
      _session.openReport.addListener(_report);
      _session.addListener(_repoChanged);
    }
    _toasts = toasts;
    // After this frame: showing notifies the toast slot's builder, which may not build during this one.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) {
        _report();
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    if (_toasts != null) {
      _session.openReport.removeListener(_report);
      _session.removeListener(_repoChanged);
    }
    capsuleMenu.dispose();
    super.dispose();
  }

  /// A report toast goes once its repository is no longer the open one: its Track would run on a closed handle.
  void _repoChanged() {
    final ShellToasts? toasts = _toasts;
    if (toasts == null) {
      return;
    }
    _reported.removeWhere((reported) {
      final (ShellToastEntry entry, ProjectRepo? repo) = reported;
      if (!toasts.shows(entry)) {
        return true;
      }
      if (identical(repo, _session.repo)) {
        return false;
      }
      toasts.dismiss(entry);
      return true;
    });
  }

  void _report() {
    if (_session.openReport.value == null) {
      return;
    }
    final ShellToasts toasts = _toasts!;
    final ProjectOpenReport report = _session.takeOpenReport()!;
    // Track acts in the repository the report is about; the toast goes when that repository closes.
    final ProjectRepo? repo = _session.repo;
    final entry = ShellToastEntry(
      tone: report.trackableRemoteBookmarks.isEmpty ? ZsToastTone.success : ZsToastTone.warn,
      stays: report.warnings.isNotEmpty,
      build: (context, dismiss) => openReportToast(
        context,
        report,
        onTrack: () {
          dismiss();
          unawaited(_track(toasts, repo, report.trackableRemoteBookmarks));
        },
        onDismiss: dismiss,
      ),
    );
    _reported
      ..retainWhere((reported) => toasts.shows(reported.$1))
      ..add((entry, repo));
    toasts.show(entry);
  }

  /// `jj bookmark track` of [symbols] in [repo]; a failure shows jj's text (else the error) as an error toast, a closed
  /// handle none.
  Future<void> _track(ShellToasts toasts, ProjectRepo? repo, List<String> symbols) async {
    try {
      await repo?.trackBookmarks(symbols);
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      // The project closed: nothing to report.
    } on Object catch (error) {
      final String text = error is ZanshinFfiException
          ? <String>[error.context ?? error.code, ...error.hints].join('\n')
          : '$error';
      toasts.show(
        ShellToastEntry(
          tone: ZsToastTone.error,
          kind: ShellToastKind.projectTrackFailed,
          build: (context, dismiss) => ZsToast(
            tone: ZsToastTone.error,
            message: TextSpan(text: text),
            // The toast draws one line: jj's further lines show in its tooltip, in mono.
            tooltip: text.contains('\n') ? text : null,
            tooltipMono: true,
            onDismiss: dismiss,
            identifier: 'project-toast-track-error',
          ),
        ),
      );
    }
  }
}
