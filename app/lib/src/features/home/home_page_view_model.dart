// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:zanshin_core/zanshin_core.dart' show RepoHandleClosedError, ZanshinFfiException;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../projects/project_capsule.dart';
import '../projects/project_repos.dart' show ProjectRepo;
import '../projects/project_session.dart';
import '../shell/project_toasts.dart';
import '../shell/shell_toasts.dart';
import 'open_report_toast.dart';

/// The project window page's own state: it refreshes [_session] each time the window turns active again, shows the
/// session's creation reports among the project's toasts and owns the project capsule's menu. It never notifies; the
/// page only calls into it.
@inject
class HomePageViewModel extends ChangeNotifier {
  /// The page's state over the open project.
  HomePageViewModel(this._session, this._projectToasts);

  final ProjectSession _session;
  final ProjectToasts _projectToasts;

  /// The project capsule's menu, kept across project switches as the capsule is.
  final capsuleMenu = ProjectCapsuleMenu();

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

  /// Shows the session's creation report — now and whenever one arrives — and takes it: "Opened ‹name›" with each
  /// warning as a warn clause, every line in the tooltip, no Undo.
  void showOpenReports() {
    _session.openReport.addListener(_reported);
    // After this frame: showing notifies the toast slot's builder, which may not build during this one.
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
  }

  @override
  void dispose() {
    _disposed = true;
    _session.openReport.removeListener(_reported);
    capsuleMenu.dispose();
    super.dispose();
  }

  // The report comes before the session says which project is open: the project's toasts open with its objects.
  void _reported() => scheduleMicrotask(_report);

  void _report() {
    if (_disposed) {
      return;
    }
    final String? root = _session.current?.path;
    final ProjectOpenReport? report = _session.takeOpenReport();
    if (root == null || report == null) {
      return;
    }
    final ShellToasts toasts = _projectToasts.of(root);
    // Track acts in the repository the report is about, once: the list keeps the message, not the offer.
    final ProjectRepo? repo = _session.repo;
    final tracked = ValueNotifier<bool>(false);
    toasts.show(
      ShellToastEntry(
        tone: report.trackableRemoteBookmarks.isEmpty ? ZsToastTone.success : ZsToastTone.warn,
        warned: report.warnings.isNotEmpty,
        listenable: tracked,
        build: (context, dismiss) => openReportToast(
          context,
          report,
          onTrack: tracked.value
              ? null
              : () {
                  tracked.value = true;
                  dismiss();
                  unawaited(_track(toasts, repo, report.trackableRemoteBookmarks));
                },
          onDismiss: dismiss,
        ),
      ),
    );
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
