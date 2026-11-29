// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:zanshin_core/zanshin_core.dart' show ZanshinFfiException;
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
    }
    capsuleMenu.dispose();
    super.dispose();
  }

  void _report() {
    if (_session.openReport.value == null) {
      return;
    }
    final ShellToasts toasts = _toasts!;
    final ProjectOpenReport report = _session.takeOpenReport()!;
    // Story 11.22: Track acts in the repository the report is about, even after a later switch.
    final ProjectRepo? repo = _session.repo;
    toasts.show(
      ShellToastEntry(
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
      ),
    );
  }

  /// `jj bookmark track` of [symbols] in [repo]; a failure shows jj's text (else the error) as an error toast.
  Future<void> _track(ShellToasts toasts, ProjectRepo? repo, List<String> symbols) async {
    try {
      await repo?.trackBookmarks(symbols);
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
