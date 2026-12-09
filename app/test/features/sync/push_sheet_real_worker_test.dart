// SPDX-License-Identifier: MIT

// The Push sheet over the REAL worker isolate and cdylib: a colocated repository with a bare `file://` remote, whose
// config breaks the push's plans. Dry runs plan without the network, so no git child runs.

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/sync/push_sheet.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart';
import 'package:zanshin/src/features/sync/remote_sync.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/app_fonts.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/jj_marker.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/test_worker.dart';

void main() {
  setUpIconRegistry();

  testWidgets("a git.private-commits that does not parse: the plan note keeps jj's marker under the part it marks, and "
      'its live region says the reason and the hints in words', (tester) async {
    final rig = _Rig(tester);
    await rig.open(<String, String>{'git.private-commits': 'gone(& x'});
    final Finder note = find.bySemanticsIdentifier('push-plan-error');

    expect(rig.model.planError?.code, 'jj.revset_parse_error');
    expectMarkerUnder(tester, box: note, marker: '^---', faulty: '& x');
    expect(
      tester.getSemantics(note),
      isSemantics(
        identifier: 'push-plan-error',
        isLiveRegion: true,
        label:
            'Expected <argument>. See https://docs.jj-vcs.dev/latest/revsets/ or use `jj help -k revsets` for revsets '
            'syntax and how to quote symbols.',
      ),
    );
    await rig.close();
  });

  testWidgets("a templates.git_push_bookmark that does not parse: the change row shows jj's diagram, and its checkbox "
      'says why in words', (tester) async {
    final rig = _Rig(tester);
    await rig.open(<String, String>{'templates.git_push_bookmark': 'nope(change_id)'});
    final Finder row = find.bySemanticsIdentifier('push-change');

    expect(rig.model.changeError?.code, 'jj.config_error');
    expectMarkerUnder(tester, box: row, marker: '^--^', faulty: 'nope');
    final ZsCheckbox checkbox = tester.widget(find.descendant(of: row, matching: find.byType(ZsCheckbox)));
    expect(checkbox.disabledReason, "Failed to parse template: Function `nope` doesn't exist.");
    await rig.close();
  });
}

/// The sheet of a new repository with one described commit on `main` and the remote `origin`.
class _Rig {
  _Rig(this.tester);

  final WidgetTester tester;
  late final PushSheetModel model;
  late final ZanshinWorker _worker;
  late final Directory _dir;
  late final RepoHandle _repo;

  /// Opens the sheet once the repository's own config sets [config], and waits for its plans.
  Future<void> open(Map<String, String> config) async {
    useShellWindow(tester);
    // In the test font every glyph is as wide as in mono.
    await loadAppFonts(tester);
    await tester.runAsync(() => _create(config));
    model = PushSheetModel(
      sync: RepoRemoteSync(() => _repo, config: (_) async => null),
      change: const (shown: ZsChangeId('@-'), rev: '@-'),
      onPushed: (_) {},
      fetch: ({remotes}) async {},
    );
    await tester.pumpWidget(
      shellHost(
        Center(
          child: SizedBox(
            width: PushSheet.width,
            height: 700,
            child: PushSheet(model: model),
          ),
        ),
      ),
    );
    await tester.runAsync(model.load);
    await tester.pump();
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    model.dispose();
    await tester.runAsync(() async {
      await _repo.close();
      await _worker.close();
      _dir.deleteSync(recursive: true);
    });
  }

  Future<void> _create(Map<String, String> config) async {
    _worker = await startTestWorker();
    _dir = Directory.systemTemp.createTempSync('zanshin_push_sheet_');
    final String root = _dir.resolveSymbolicLinksSync();
    final path = '$root/repo';
    Directory(path).createSync();
    await _git(root, <String>['init', '--bare', '-b', 'main', 'origin.git']);
    await _git(path, <String>['init', '-b', 'main']);
    await _git(path, <String>['config', 'user.email', 'test@test.invalid']);
    await _git(path, <String>['config', 'user.name', 'Test']);
    await _git(path, <String>['commit', '--allow-empty', '-m', 'init', '--no-gpg-sign']);
    await _git(path, <String>['remote', 'add', 'origin', 'file://$root/origin.git']);
    _repo = await _worker.convert(path);
    for (final MapEntry<String, String>(:key, :value) in config.entries) {
      await _worker.configSet(const ConfigScopeTarget(ConfigScope.repo), key, value, workspaceRoot: path);
    }
  }
}

Future<void> _git(String path, List<String> args) async {
  final ProcessResult result = await Process.run('git', <String>['-C', path, ...args]);
  expect(result.exitCode, 0, reason: 'git ${args.join(' ')}: ${result.stderr}');
}
