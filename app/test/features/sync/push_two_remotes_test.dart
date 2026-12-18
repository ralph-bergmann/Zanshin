// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin/src/features/sync/push_sheet.dart';
import 'package:zanshin/src/features/sync/push_sheet_model.dart';
import 'package:zanshin/src/features/window/app_windows.dart' show pushWindowSpec;
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../helpers/app_fonts.dart';
import '../../helpers/fake_remote_sync.dart';
import '../../helpers/icon_registry.dart';
import '../../helpers/peek_ids.dart' show restingMouse;
import '../../helpers/push_repo.dart';
import '../../helpers/shell_host.dart';
import '../../helpers/tab_walk.dart';

/// The texts at the right of a second remote's line.
const _off = 'will not be pushed';
const _on = 'will create a new bookmark';

const _beta = 'push-row-bookmark-beta-check';
const _betaUpstream = 'push-row-bookmark-beta-upstream-check';

void main() {
  setUpIconRegistry();

  testWidgets('the window opens: the line of a second remote starts with a small checkbox, off and dimmed; jj git push '
      'stays', (tester) async {
    final _Rig rig = await _open(tester);
    expect(_box(tester, _betaUpstream), (value: false, enabled: true));
    expect(tester.widget<ZsCheckbox>(_checkbox(_betaUpstream)).size, ZsCheckboxSize.sm);
    expect(
      tester.getRect(_id(_betaUpstream)).right,
      lessThan(
        tester.getRect(find.descendant(of: _id('push-row-bookmark-beta'), matching: find.text('upstream'))).left,
      ),
    );
    expect(find.text(_off), findsOneWidget);
    final ZsColors colors = ZsColors.of(tester.element(_id('push-row-bookmark-beta')));
    expect(_lineColor(tester, 'push-row-bookmark-beta', 'new, at'), colors.textDim);
    expect(_tip(tester, find.text(_off)), (
      'beta isn’t on upstream yet, and jj doesn’t create it there by itself. Pick this line to create it there.',
      null,
    ));
    expect(_command(tester), 'jj git push');
    for (final row in <String>['docs', 'main']) {
      expect(_id('push-row-bookmark-$row-upstream-check'), findsNothing, reason: '$row is on both');
    }
    await rig.close();
  });

  testWidgets('the first tick by hand changes only its own row; one push per set of remotes, the whole set first', (
    tester,
  ) async {
    final _Rig rig = await _open(tester);
    final Map<String, Rect> before = _rows(tester);
    await _tap(tester, 'push-row-bookmark-docs-check');
    expect(_box(tester, _beta).value, isTrue);
    expect(_box(tester, _betaUpstream).value, isFalse);
    expect(_box(tester, 'push-row-bookmark-docs-check').value, isFalse);
    expect(_box(tester, 'push-row-bookmark-main-check').value, isTrue);
    expect(_rows(tester), before);
    expect(_command(tester), 'jj git push --bookmark main\njj git push --remote origin --bookmark beta');

    await _tap(tester, _betaUpstream);
    expect(_box(tester, _betaUpstream).value, isTrue);
    expect(_rows(tester), before);
    expect(_command(tester), 'jj bookmark track beta@upstream\njj git push --bookmark beta --bookmark main');
    final ZsColors colors = ZsColors.of(tester.element(_id('push-row-bookmark-beta')));
    expect(_lineColor(tester, 'push-row-bookmark-beta', 'new, at'), colors.add);
    expect(_tip(tester, find.text(_on)), (
      'Push creates beta on upstream. From then on jj git push keeps it up to date there too.',
      'jj bookmark track beta@upstream',
    ));

    await _tap(tester, 'push-submit');
    await tester.pump(const Duration(seconds: 1));
    expect(rig.ran, <String>['track beta@upstream', 'jj git push --bookmark beta --bookmark main']);
    expect(rig.repo.onRemotes, <String>{'origin beta', 'upstream beta', 'origin main', 'upstream main'});
    await rig.close();
  });

  testWidgets('All creates the bookmark on the second remote, and it stays so after a tick by hand', (tester) async {
    final _Rig rig = await _open(tester);
    await _tap(tester, 'push-mode-all');
    expect(_command(tester), 'jj git push --all');
    expect(_box(tester, _betaUpstream).value, isTrue);
    expect(_tip(tester, find.text(_on)).$2, isNull, reason: 'the footer shows no track command');
    await _tap(tester, 'push-row-bookmark-docs-check');
    expect(_box(tester, _betaUpstream).value, isTrue);
    expect(_command(tester), 'jj bookmark track beta@upstream\njj git push --bookmark beta --bookmark main');
    await rig.close();
  });

  testWidgets('unticking the row turns its small checkbox off; ticking that ticks the row too', (tester) async {
    final _Rig rig = await _open(tester);
    await _tap(tester, _betaUpstream);
    expect((_box(tester, _beta).value, _box(tester, _betaUpstream).value), (true, true));
    await _tap(tester, _beta);
    expect((_box(tester, _beta).value, _box(tester, _betaUpstream).value), (false, false));
    await _tap(tester, _betaUpstream);
    expect((_box(tester, _beta).value, _box(tester, _betaUpstream).value), (true, true));
    await _tap(tester, _betaUpstream);
    expect((_box(tester, _beta).value, _box(tester, _betaUpstream).value), (true, false));
    await rig.close();
  });

  testWidgets(
    'a commit jj refuses: the small checkbox is off and disabled until Allow, and again once it is taken back',
    (
      tester,
    ) async {
      final _Rig rig = await _open(
        tester,
        refs: <RepoRef>[
          RepoRef('beta', on: _onOrigin, rejection: rejected(<PushRejectReason>[PushRejectReason.noDescription])),
          RepoRef('main', on: _onBoth),
        ],
      );
      expect(_box(tester, _betaUpstream), (value: false, enabled: false));
      expect(tester.widget<ZsCheckbox>(_checkbox(_betaUpstream)).disabledReason, _undescribed.message);
      expect(_tip(tester, find.text(_off)), (_undescribed.message, null), reason: 'no tooltip asks for a tick');
      await _tap(tester, 'push-allow-emptyDescription');
      expect(_box(tester, _betaUpstream), (value: false, enabled: true));
      await _tap(tester, _betaUpstream);
      expect((_box(tester, _beta).value, _box(tester, _betaUpstream).value), (true, true));
      expect(_command(tester), endsWith('jj git push --bookmark beta --bookmark main --allow-empty-description'));
      await _tap(tester, 'push-allow-emptyDescription');
      expect(_box(tester, _beta), (value: false, enabled: false));
      expect(_box(tester, _betaUpstream), (value: false, enabled: false));
      expect(_command(tester), 'jj git push --bookmark main');
      await rig.close();
    },
  );

  testWidgets('a commit jj refuses on the second remote alone: the row can be ticked, and taking Allow back turns off '
      'the small checkbox only', (tester) async {
    final _Rig rig = await _open(
      tester,
      refs: <RepoRef>[
        RepoRef('beta', on: _onOrigin, rejection: _undescribed, rejectedOn: const <String>{'upstream'}),
        RepoRef('main', on: _onBoth),
      ],
    );
    await _tap(tester, _beta);
    expect(_box(tester, _beta), (value: false, enabled: true));
    await _tap(tester, _beta);
    expect((_box(tester, _beta).value, _box(tester, _betaUpstream)), (true, (value: false, enabled: false)));
    await _tap(tester, 'push-allow-emptyDescription');
    await _tap(tester, _betaUpstream);
    expect(_command(tester), endsWith('jj git push --bookmark beta --bookmark main --allow-empty-description'));
    await _tap(tester, 'push-allow-emptyDescription');
    expect((_box(tester, _beta).value, _box(tester, _betaUpstream)), (true, (value: false, enabled: false)));
    expect(_command(tester), 'jj git push --bookmark main\njj git push --remote origin --bookmark beta');
    await rig.close();
  });

  testWidgets('a commit that only origin has is refused on upstream: a tick in another row leaves the bookmark to '
      'origin alone, until Allow', (tester) async {
    final _Rig rig = await _open(
      tester,
      refs: <RepoRef>[
        RepoRef('main', on: _onBoth),
        RepoRef('wip', on: _onBoth, rejection: _undescribed, rejectedOn: const <String>{'upstream'}),
      ],
    );
    const wip = 'push-row-bookmark-wip';
    void goesToOrigin() {
      expect(_box(tester, '$wip-check').value, isTrue);
      expect((_pill(tester, wip, 'origin'), _pill(tester, wip, 'upstream')), (null, 'not sent'));
      expect(_command(tester), 'jj git push --remote origin --bookmark wip');
      expect(_enabled(tester, 'push-submit'), isTrue);
    }

    await _tap(tester, 'push-row-bookmark-main-check');
    goesToOrigin();
    await _tap(tester, 'push-allow-emptyDescription');
    expect(_pill(tester, wip, 'upstream'), isNull);
    expect(_command(tester), 'jj git push --bookmark wip --allow-empty-description');
    await _tap(tester, 'push-allow-emptyDescription');
    goesToOrigin();
    await rig.close();
  });

  testWidgets('a bookmark whose name jj refuses on upstream: a tick in another row leaves it to origin alone', (
    tester,
  ) async {
    final _Rig rig = await _open(
      tester,
      refs: <RepoRef>[
        RepoRef(
          'fix',
          on: const <String, OnRemote>{'origin': OnRemote.older, 'upstream': OnRemote.untrackedConflicted},
        ),
        RepoRef('main', on: _onBoth),
      ],
    );
    await _tap(tester, 'push-row-bookmark-main-check');
    expect(_box(tester, 'push-row-bookmark-fix-check').value, isTrue);
    expect(_pill(tester, 'push-row-bookmark-fix', 'upstream'), 'refused');
    expect(_command(tester), 'jj git push --remote origin --bookmark fix');
    await rig.close();
  });

  testWidgets('two pushes: only the one whose bookmark needs an Allow flag has it', (tester) async {
    final _Rig rig = await _open(
      tester,
      refs: <RepoRef>[
        RepoRef('beta', on: _onOrigin, rejection: _undescribed),
        RepoRef('docs', on: _onBoth),
        RepoRef('main', on: _onBoth),
      ],
    );
    await _tap(tester, 'push-allow-emptyDescription');
    await _tap(tester, 'push-row-bookmark-docs-check');
    expect(
      _command(tester),
      'jj git push --bookmark main\njj git push --remote origin --bookmark beta --allow-empty-description',
    );
    await rig.close();
  });

  testWidgets(
    'the note names a remote that a push sends nothing to, though another push does, and none that a push does '
    'not go to',
    (tester) async {
      final _Rig one = await _open(tester);
      await _tap(tester, 'push-row-bookmark-docs-check');
      await _tap(tester, 'push-row-bookmark-main-check');
      expect(_command(tester), 'jj git push --remote origin --bookmark beta');
      expect(_id('push-empty-remotes'), findsNothing, reason: 'the push does not go to upstream');
      await one.close();

      final _Rig two = await _open(
        tester,
        refs: <RepoRef>[
          RepoRef(
            'loose',
            on: const <String, OnRemote>{'origin': OnRemote.older, 'upstream': OnRemote.untrackedEqual},
          ),
          RepoRef('zeta', on: const <String, OnRemote>{'upstream': OnRemote.older}),
        ],
      );
      for (var i = 0; i < 2; i++) {
        await _tap(tester, 'push-row-bookmark-zeta-check');
      }
      expect(
        _command(tester),
        'jj bookmark track loose@upstream\njj git push --bookmark loose\njj git push --remote upstream --bookmark zeta',
      );
      expect(
        tester.widget<Text>(find.descendant(of: _id('push-empty-remotes'), matching: find.byType(Text))).data,
        'One of the pushes sends nothing to upstream. jj still runs git push there, which fails, and then that push is '
        'not recorded.',
        reason: 'zeta goes there',
      );
      await two.close();
    },
  );

  testWidgets('a bookmark that only its second remote takes: unticking that one, or taking back the Allow that let the '
      'other one take it, unticks the row', (tester) async {
    for (final throughAllow in <bool>[false, true]) {
      final _Rig rig = await _open(
        tester,
        refs: <RepoRef>[
          RepoRef('beta', on: _onOrigin, rejection: _undescribed, rejectedOn: const <String>{'origin'}),
          RepoRef('main', on: _onBoth),
        ],
      );
      await _tap(tester, 'push-mode-all');
      expect((_box(tester, _beta).value, _box(tester, _betaUpstream).value), (true, true));
      if (throughAllow) {
        // By hand before Allow: the row then keeps that origin does not take it.
        for (final box in <String>['push-row-bookmark-main-check', 'push-row-bookmark-main-check']) {
          await _tap(tester, box);
        }
        await _tap(tester, 'push-allow-emptyDescription');
      }
      await _tap(tester, _betaUpstream);
      if (throughAllow) {
        expect(
          (_box(tester, _beta).value, _box(tester, _betaUpstream).value),
          (true, false),
          reason: 'origin takes it',
        );
        await _tap(tester, 'push-allow-emptyDescription');
      }
      expect(_box(tester, _beta), (value: false, enabled: false), reason: 'through Allow: $throughAllow');
      expect(_box(tester, _betaUpstream), (value: false, enabled: false));
      expect(_command(tester), 'jj git push --bookmark main');
      await rig.close();
    }
  });

  testWidgets('three remotes, two of them the default ones: a small checkbox for each second one; a push names its '
      'remotes unless they are the default ones', (tester) async {
    final _Rig rig = await _open(
      tester,
      remotes: <String>['origin', 'upstream', 'mirror'],
      configure: (repo) => repo.pushRemoteNames = <String>['origin', 'upstream'],
      refs: <RepoRef>[
        RepoRef('beta', on: _onOrigin),
        RepoRef('main', on: const <String, OnRemote>{..._onBoth, 'mirror': OnRemote.older}),
      ],
    );
    await _tap(tester, 'push-remote-mirror');
    await tester.pump(const Duration(seconds: 1));
    await _tap(tester, _betaUpstream);
    expect(_box(tester, _betaUpstream).value, isTrue);
    expect(_box(tester, 'push-row-bookmark-beta-mirror-check'), (value: false, enabled: true));
    const pushes = <String>[
      'jj git push --remote origin --remote upstream --remote mirror --bookmark main',
      'jj git push --bookmark beta',
    ];
    expect(_command(tester), <String>['jj bookmark track beta@upstream', ...pushes].join('\n'));
    await _tap(tester, 'push-submit');
    await tester.pump(const Duration(seconds: 1));
    expect(rig.ran, <String>['track beta@upstream', ...pushes]);
    expect(rig.repo.onRemotes, <String>{
      for (final remote in <String>['origin', 'upstream', 'mirror']) '$remote main',
      'origin beta',
      'upstream beta',
    });
    await rig.close();
  });

  testWidgets('a bookmark that tracks upstream before it exists there, and is on no remote: no small checkbox, one '
      'track, one push', (tester) async {
    final _Rig rig = await _open(
      tester,
      refs: <RepoRef>[
        RepoRef('fresh', on: const <String, OnRemote>{'upstream': OnRemote.pending}),
      ],
    );
    await _tap(tester, 'push-mode-tracked');
    for (final remote in <String>['origin', 'upstream']) {
      expect(_id('push-row-bookmark-fresh-$remote-check'), findsNothing);
    }
    await _tap(tester, 'push-row-bookmark-fresh-check');
    await _tap(tester, 'push-row-bookmark-fresh-check');
    expect(_command(tester), 'jj bookmark track fresh@origin\njj git push --bookmark fresh');
    await _tap(tester, 'push-submit');
    await tester.pump(const Duration(seconds: 1));
    expect(rig.repo.onRemotes, <String>{'origin fresh', 'upstream fresh'});
    await rig.close();
  });

  testWidgets('while it pushes, the window names only the remotes that something goes to, in the order of the chips', (
    tester,
  ) async {
    for (final (List<RepoRef> refs, String text) in <(List<RepoRef>, String)>[
      (<RepoRef>[RepoRef('beta', on: _onOrigin), RepoRef('docs', on: _onBoth)], 'Pushing to origin…'),
      (
        <RepoRef>[
          RepoRef('alpha', on: const <String, OnRemote>{'upstream': OnRemote.older}),
          RepoRef('beta', on: _onOrigin),
          RepoRef('docs', on: _onBoth),
        ],
        'Pushing to origin, upstream…',
      ),
    ]) {
      final _Rig rig = await _open(tester, refs: refs);
      await _tap(tester, 'push-row-bookmark-docs-check');
      rig.repo.pushGate = Completer<void>();
      await _tap(tester, 'push-submit');
      expect(find.text(text), findsOneWidget);
      rig.repo.pushGate!.complete();
      await tester.pump(const Duration(seconds: 1));
      await rig.close();
    }
  });

  testWidgets(
    'only upstream chosen: the row checkbox alone creates the bookmark there, tracked first where jj needs it',
    (
      tester,
    ) async {
      final _Rig rig = await _open(
        tester,
        refs: <RepoRef>[
          RepoRef('beta', on: _onOrigin),
          RepoRef('fresh'),
          RepoRef('gamma', on: <String, OnRemote>{'origin': OnRemote.synced}),
        ],
      );
      await _tap(tester, 'push-remote-origin');
      await tester.pump(const Duration(seconds: 1));
      for (final row in <String>['beta', 'fresh', 'gamma']) {
        expect(_id('push-row-bookmark-$row-upstream-check'), findsNothing, reason: row);
        await _tap(tester, 'push-row-bookmark-$row-check');
        expect(_box(tester, 'push-row-bookmark-$row-check').value, isTrue, reason: row);
      }
      expect(
        _command(tester),
        'jj bookmark track beta@upstream\n'
        'jj bookmark track gamma@upstream\n'
        'jj git push --remote upstream --bookmark beta --bookmark fresh --bookmark gamma',
      );
      await _tap(tester, 'push-submit');
      await tester.pump(const Duration(seconds: 1));
      expect(rig.repo.onRemotes, <String>{'upstream beta', 'upstream fresh', 'origin gamma', 'upstream gamma'});
      await rig.close();
    },
  );

  testWidgets('other remotes: a bookmark that was not picked for upstream loses its tick, and is never created there', (
    tester,
  ) async {
    final _Rig rig = await _open(tester);
    await _tap(tester, 'push-row-bookmark-docs-check');
    expect(_box(tester, _beta).value, isTrue);
    await _tap(tester, 'push-remote-origin');
    await tester.pump(const Duration(seconds: 1));
    expect(_box(tester, _beta).value, isFalse);
    expect(_command(tester), 'jj git push --remote upstream --bookmark main');
    await _tap(tester, 'push-remote-origin');
    await tester.pump(const Duration(seconds: 1));
    expect((_box(tester, _beta).value, _box(tester, _betaUpstream).value), (false, false));
    expect(_command(tester), 'jj git push --bookmark main');
    await rig.close();
  });

  testWidgets('while the dry runs are out the place of the small checkbox is free: no id moves with the answer', (
    tester,
  ) async {
    await loadAppFonts(tester);
    for (final width in <double>[560, 760]) {
      final gate = Completer<void>();
      final _Rig rig = await _open(tester, width: width, configure: (repo) => repo.dryRunGate = gate, shows: false);
      expect(_id('push-early-bookmark-beta'), findsOneWidget);
      expect(find.byType(ZsCheckbox), findsOneWidget, reason: 'the change row alone');
      final Map<String, Offset> early = _ids(tester, 'push-early-bookmark');
      rig.repo.dryRunGate = null;
      gate.complete();
      await tester.pump(const Duration(seconds: 1));
      expect(_box(tester, _betaUpstream).value, isFalse);
      expect(_ids(tester, 'push-row-bookmark'), early, reason: '$width wide');
      await rig.close();
    }
  });

  testWidgets('the answer moves no remote name and no id sideways, whatever upstream has of a bookmark that is new on '
      'origin', (tester) async {
    await loadAppFonts(tester);
    for (final width in <double>[560, 760]) {
      final gate = Completer<void>();
      final _Rig rig = await _open(
        tester,
        width: width,
        refs: <RepoRef>[
          for (final OnRemote state in OnRemote.values) RepoRef(state.name, on: <String, OnRemote>{'upstream': state}),
        ],
        configure: (repo) => repo.dryRunGate = gate,
        shows: false,
      );
      final Map<String, double> early = _lefts(tester, 'push-early-bookmark');
      rig.repo.dryRunGate = null;
      gate.complete();
      await tester.pump(const Duration(seconds: 1));
      final Map<String, double> answered = _lefts(tester, 'push-row-bookmark');
      expect(
        answered.keys,
        containsAll(<String>[
          for (final OnRemote state in OnRemote.values) ...<String>[
            '${state.name} origin',
            '${state.name} upstream',
            '${state.name} origin ${'b' * 12}',
          ],
        ]),
      );
      // The answer takes the ids from a line that the push leaves as it is, so only those that stay compare.
      expect(early.keys, containsAll(answered.keys), reason: 'nothing appears only with the answer, $width wide');
      expect(answered, <String, Matcher>{
        for (final String at in answered.keys) at: moreOrLessEquals(early[at]!, epsilon: .01),
      }, reason: '$width wide');
      await rig.close();
    }
  });

  for (final (OnRemote state, String reason) in <(OnRemote, String)>[
    (OnRemote.untrackedDiverged, 'upstream already has a different fix.'),
    (OnRemote.untrackedNewer, 'upstream’s fix is ahead of yours — there is nothing to push.'),
  ]) {
    group('a bookmark that is new on origin and ${state.untracked!.name} on upstream', () {
      const row = 'push-row-bookmark-fix';
      const onOrigin = '$row-origin-check';

      Future<_Rig> blocked(WidgetTester tester) => _open(
        tester,
        refs: <RepoRef>[
          RepoRef('fix', on: <String, OnRemote>{'upstream': state}),
          RepoRef('main', on: _onBoth),
        ],
      );

      void offAndDisabled(WidgetTester tester, {required String command}) {
        expect(_box(tester, onOrigin), (value: false, enabled: false));
        expect(_box(tester, '$row-check'), (value: false, enabled: false));
        expect(_pill(tester, row, 'origin'), _off);
        expect(_tip(tester, _checkbox(onOrigin)), (reason, null));
        expect(_command(tester), command);
      }

      testWidgets("origin's line starts with a small checkbox, off and disabled, with the row's reason", (
        tester,
      ) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        final _Rig rig = await blocked(tester);
        offAndDisabled(tester, command: 'jj git push');
        expect(tester.widget<ZsCheckbox>(_checkbox(onOrigin)).size, ZsCheckboxSize.sm);
        expect(
          tester.getRect(_id(onOrigin)).left,
          tester.getRect(find.descendant(of: _id(row), matching: find.text('upstream'))).left,
          reason: 'it fills the indent',
        );
        expect(
          tester.widget<ZsTooltip>(find.descendant(of: _checkbox(onOrigin), matching: find.byType(ZsTooltip))).message,
          reason,
        );
        expect(_tip(tester, find.text(_off)), (reason, null));
        expect(
          tester.getSemantics(_id(onOrigin)),
          isSemantics(
            label: 'fix on origin, $_off',
            hint: reason,
            hasCheckedState: true,
            isChecked: false,
            hasEnabledState: true,
            isEnabled: false,
            hasTapAction: false,
          ),
        );

        // Two tooltips with the same text stand around the disabled box.
        await restingMouse(tester, tester.getCenter(_id(onOrigin)));
        await tester.pump(const Duration(seconds: 1));
        expect(_bubbles(tester), <String>[reason]);
        await rig.close();
        semantics.dispose();
      });

      testWidgets('a click and Space on the small checkbox change neither the row nor the footer', (tester) async {
        final _Rig rig = await blocked(tester);
        await tester.tap(_id(onOrigin), warnIfMissed: false);
        await tester.pump(const Duration(seconds: 1));
        offAndDisabled(tester, command: 'jj git push');

        // Tab skips a disabled control, but one that is disabled while it has the focus keeps it. The first Space unticks
        // what All sends; the others must reach no other control either.
        await _tap(tester, 'push-mode-all');
        await tabTo(tester, onOrigin);
        for (var i = 0; i < 3; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.space);
          await tester.pump(const Duration(seconds: 1));
          expect(focusedIdentifier(), onOrigin, reason: 'after Space ${i + 1}');
          offAndDisabled(tester, command: 'jj git push --bookmark main');
          expect(_bubbles(tester).length, lessThanOrEqualTo(1), reason: 'after Space ${i + 1}');
        }
        await rig.close();
      });

      testWidgets('All sends it to origin: the small checkbox says so, and unticking it turns it off and disables it', (
        tester,
      ) async {
        final _Rig rig = await blocked(tester);
        await _tap(tester, 'push-mode-all');
        expect(_box(tester, onOrigin), (value: true, enabled: true));
        expect(_box(tester, '$row-check').value, isTrue);
        expect(_pill(tester, row, 'origin'), _on);
        expect(_tip(tester, find.text(_on)), (
          'Push creates fix on origin. From then on jj git push keeps it up to date there too.',
          null,
        ));
        expect(_command(tester), 'jj git push --all');
        await _tap(tester, onOrigin);
        offAndDisabled(tester, command: 'jj git push --bookmark main');
        await rig.close();
      });

      testWidgets('while All sends it to a third remote too, the small checkbox can be unticked and ticked again', (
        tester,
      ) async {
        final _Rig rig = await _open(
          tester,
          remotes: <String>['origin', 'github', 'upstream'],
          refs: <RepoRef>[
            RepoRef('fix', on: <String, OnRemote>{'upstream': state}),
            RepoRef('main', on: <String, OnRemote>{..._onBoth, 'github': OnRemote.older}),
          ],
        );
        await _tap(tester, 'push-mode-all');
        expect(_box(tester, onOrigin), (value: true, enabled: true));
        expect(_command(tester), 'jj git push --all');

        await _tap(tester, onOrigin);
        expect(_box(tester, onOrigin), (value: false, enabled: true));
        expect(_box(tester, '$row-check').value, isTrue);
        expect(_tip(tester, _checkbox(onOrigin)), (
          'fix isn’t on origin yet, and jj doesn’t create it there by itself. Pick this line to create it there.',
          null,
        ));
        expect(_command(tester), 'jj git push --bookmark main\njj git push --remote github --bookmark fix');

        await _tap(tester, onOrigin);
        expect(_box(tester, onOrigin), (value: true, enabled: true));
        expect(_box(tester, '$row-check').value, isTrue);
        expect(
          _command(tester),
          'jj git push --bookmark main\njj git push --remote origin --remote github --bookmark fix',
        );
        await rig.close();
      });

      testWidgets('tracked on origin already, jj git push sends it there: the small checkbox is on until it is '
          'unticked', (tester) async {
        final _Rig rig = await _open(
          tester,
          refs: <RepoRef>[
            RepoRef('docs', on: _onBoth),
            RepoRef('fix', on: <String, OnRemote>{'origin': OnRemote.pending, 'upstream': state}),
            RepoRef('main', on: _onBoth),
          ],
        );
        expect(_box(tester, onOrigin), (value: true, enabled: true));
        expect(_command(tester), 'jj git push');

        await _tap(tester, 'push-row-bookmark-docs-check');
        expect(_box(tester, onOrigin), (value: true, enabled: true));
        expect(_command(tester), 'jj git push --bookmark main\njj git push --remote origin --bookmark fix');

        await _tap(tester, onOrigin);
        offAndDisabled(tester, command: 'jj git push --bookmark main');
        await rig.close();
      });
    });
  }

  testWidgets('a tick moves no row, at any width of the window and beside any remote name', (tester) async {
    await loadAppFonts(tester);
    for (final remote in <String>['up', 'upstream', 'github-mirror', 'a-remote-name-of-the-company']) {
      for (double width = pushWindowSpec.size!.width; width <= 800; width += 20) {
        final _Rig rig = await _open(
          tester,
          width: width,
          remotes: <String>['origin', remote],
          refs: <RepoRef>[
            RepoRef('beta', on: _onOrigin),
            RepoRef('docs', on: <String, OnRemote>{'origin': OnRemote.older, remote: OnRemote.older}),
            RepoRef(
              'main',
              on: <String, OnRemote>{'origin': OnRemote.older, remote: OnRemote.older},
              outside: <String>{remote},
            ),
          ],
        );
        final Map<String, Rect> before = _rows(tester);
        for (final box in <String>['docs', 'beta-$remote', 'beta-$remote', 'beta', 'beta-$remote', 'main']) {
          await _tap(tester, 'push-row-bookmark-$box-check');
          expect(_rows(tester), before, reason: '$remote, $width wide, after $box');
        }
        await rig.close();
      }
    }
  });

  testWidgets('Tab goes from the row checkbox to the small one, then to the chip over the lines; Space toggles it', (
    tester,
  ) async {
    final _Rig rig = await _open(
      tester,
      refs: <RepoRef>[
        RepoRef('beta', on: _onOrigin, rejection: rejected(<PushRejectReason>[PushRejectReason.noDescription])),
      ],
    );
    await _tap(tester, 'push-allow-emptyDescription');
    await expectTabWalk(tester, _beta, <String>[_betaUpstream, 'push-allow-emptyDescription']);
    await tabTo(tester, _betaUpstream);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect((_box(tester, _beta).value, _box(tester, _betaUpstream).value), (true, true));
    expect(focusedIdentifier(), _betaUpstream);
    await rig.close();
  });

  testWidgets('VoiceOver reads the small checkbox with the bookmark, the remote, its state and the text at the right', (
    tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final _Rig rig = await _open(tester);
    for (final (bool ticked, String text) in <(bool, String)>[(false, _off), (true, _on)]) {
      if (ticked) {
        await _tap(tester, _betaUpstream);
      }
      expect(
        tester.getSemantics(_id(_betaUpstream)),
        isSemantics(
          label: 'beta on upstream, $text',
          hasCheckedState: true,
          isChecked: ticked,
          isEnabled: true,
          hasTapAction: true,
          isFocusable: true,
        ),
      );
    }
    await rig.close();
    semantics.dispose();
  });

  testWidgets('a tag on a second remote: its own words, its own track command', (tester) async {
    final _Rig rig = await _open(
      tester,
      refs: <RepoRef>[
        RepoRef('main', on: _onBoth),
        RepoRef('v2', kind: PushRefKind.tag, on: _onOrigin),
      ],
    );
    await _tap(tester, 'push-row-tag-v2-upstream-check');
    expect(_command(tester), 'jj tag track v2@upstream\njj git push --bookmark main --tag v2');
    expect(_tip(tester, find.text('will create a new tag')), (
      'Push creates v2 on upstream. From then on jj git push keeps it up to date there too.',
      'jj tag track v2@upstream',
    ));
    await rig.close();
  });

  testWidgets("the check covers both pushes: jj refuses the second one's dry run, and the footer says why", (
    tester,
  ) async {
    final _Rig rig = await _open(tester);
    final PushAnswer plans = rig.repo.pushAnswer;
    rig.repo.pushAnswer = (request) => request.dryRun && listEquals(request.remotes, <String>['origin'])
        ? pushResult(
            <String, List<PushRef>>{'origin': const <PushRef>[]},
            failure: const PushFailure(kind: PushFailureKind.commitRejected, message: "Won't push commit 0123456789ab"),
          )
        : plans(request);
    await _tap(tester, 'push-row-bookmark-docs-check');
    expect(_command(tester), 'jj git push --bookmark main\njj git push --remote origin --bookmark beta');
    expect(find.text("Won't push commit 0123456789ab"), findsOneWidget);
    expect(_enabled(tester, 'push-submit'), isFalse);
    await rig.close();
  });

  group('one of two pushes does not succeed', () {
    /// The window with `main` for both remotes and `beta` for origin alone.
    Future<_Rig> twoPushes(WidgetTester tester) async {
      final _Rig rig = await _open(tester);
      await _tap(tester, 'push-row-bookmark-docs-check');
      return rig;
    }

    testWidgets('the first: the second does not run, and the result has both rows with their remotes', (tester) async {
      final _Rig rig = await twoPushes(tester);
      rig.repo.answerPush = (request, result) => pushResult(
        <String, List<PushRef>>{
          for (final PushRemote remote in result.remotes)
            remote.name: <PushRef>[
              for (final PushRef ref in remote.refs)
                withStatus(ref, remote.name == 'origin' ? PushRefStatus.pushed : PushRefStatus.notReached),
            ],
        },
        finished: <String>{'origin'},
        stoppedAt: 'upstream',
        failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Could not resolve host'),
      );
      await _tap(tester, 'push-submit');
      await tester.pump(const Duration(seconds: 1));
      expect(rig.ran, <String>['jj git push --bookmark main']);
      expect(_result(tester), <String>[
        'beta | origin: not pushed',
        'main | origin: pushed | upstream: not pushed',
      ]);
      expect(
        _note(tester),
        'Could not resolve host\n'
        'The push stopped at upstream. The push to origin is done.\n'
        'Nothing was recorded.',
      );

      rig.repo.answerPush = (_, result) => result;
      await _tap(tester, 'push-again');
      await tester.pump(const Duration(seconds: 1));
      expect(rig.ran.skip(1), <String>[
        'jj git push --bookmark main',
        'jj git push --remote origin --bookmark beta',
      ], reason: 'jj recorded nothing, so nothing counts as pushed');
      await rig.close();
    });

    testWidgets('the second: what the first one sent is recorded, and Push again sends only the rest', (tester) async {
      final _Rig rig = await twoPushes(tester);
      rig.repo.answerPush = (request, result) => request.remotes == null
          ? result
          : pushResult(
              <String, List<PushRef>>{
                'origin': <PushRef>[
                  for (final PushRef ref in result.remotes.single.refs) withStatus(ref, PushRefStatus.notReached),
                ],
              },
              stoppedAt: 'origin',
              failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Could not resolve host'),
            );
      await _tap(tester, 'push-submit');
      await tester.pump(const Duration(seconds: 1));
      expect(_result(tester), <String>['beta | origin: not pushed', 'main | origin: pushed | upstream: pushed']);
      expect(
        _note(tester),
        'Could not resolve host\n'
        'The push stopped at origin.\n'
        'Only the first push is recorded.',
      );
      expect(_focused(tester), 'push-done', reason: 'Done keeps the focus and ↩');

      rig.repo.answerPush = (_, result) => result;
      final int before = rig.ran.length;
      await _tap(tester, 'push-again');
      await tester.pump(const Duration(seconds: 1));
      expect(rig.ran.skip(before), <String>['jj git push --remote origin --bookmark beta']);
      expect(rig.repo.onRemotes, <String>{'origin main', 'upstream main', 'origin beta'});
      await rig.close();
    });

    testWidgets('jj refuses the second before the network: its words, and the rest can be pushed again', (
      tester,
    ) async {
      final _Rig rig = await twoPushes(tester);
      rig.repo.answerPush = (request, result) =>
          request.remotes == null ? result : throw const ZanshinFfiException('jj.git_push_failed', 'remote hung up');
      await _tap(tester, 'push-submit');
      await tester.pump(const Duration(seconds: 1));
      expect(_result(tester), <String>['beta | origin: not pushed', 'main | origin: pushed | upstream: pushed']);
      expect(_note(tester), 'remote hung up\nOnly the first push is recorded.');
      await rig.close();
    });

    testWidgets('Stop during the second: the note says what origin may have, and Push again sends the rest', (
      tester,
    ) async {
      final _Rig rig = await twoPushes(tester);
      final first = Completer<void>();
      rig.repo.pushGate = first;
      await _tap(tester, 'push-submit');
      final second = Completer<void>();
      rig.repo.pushGate = second;
      first.complete();
      await tester.pump(const Duration(seconds: 1));
      expect(rig.ran.last, 'jj git push --remote origin --bookmark beta');
      expect(_enabled(tester, 'push-cancel'), isTrue);
      await _tap(tester, 'push-cancel');
      await tester.pump(const Duration(seconds: 1));
      expect(_result(tester), <String>['beta | origin: not pushed', 'main | origin: pushed | upstream: pushed']);
      expect(
        _note(tester),
        'Push stopped. origin may already have taken more bookmarks or tags; jj recorded none of those. A Fetch '
        'shows what origin has.',
      );
      rig.repo.pushGate = null;
      final int before = rig.ran.length;
      await _tap(tester, 'push-again');
      await tester.pump(const Duration(seconds: 1));
      expect(rig.ran.skip(before), <String>['jj git push --remote origin --bookmark beta']);
      await rig.close();
    });

    /// [over], or [twoPushes], whose first push goes through although the user stopped it.
    Future<_Rig> stopTooLate(WidgetTester tester, {_Rig? over}) async {
      final _Rig rig = over ?? await twoPushes(tester);
      final first = Completer<void>();
      rig.repo
        ..pushGate = first
        ..cancelTooLate = true;
      await _tap(tester, 'push-submit');
      await _tap(tester, 'push-cancel');
      rig.repo.pushGate = null;
      first.complete();
      await tester.pump(const Duration(seconds: 1));
      return rig;
    }

    testWidgets('a Stop that comes too late for the first: the second does not run, and Push again sends the rest', (
      tester,
    ) async {
      final _Rig rig = await stopTooLate(tester);
      expect(rig.ran, <String>['jj git push --bookmark main']);
      expect(_result(tester), <String>['beta | origin: not pushed', 'main | origin: pushed | upstream: pushed']);
      expect(_note(tester), 'Push stopped. Nothing more was sent.');
      expect(_command(tester), 'jj git push --bookmark main', reason: 'the footer lists what ran');
      await _tap(tester, 'push-again');
      await tester.pump(const Duration(seconds: 1));
      expect(rig.ran.skip(1), <String>['jj git push --remote origin --bookmark beta']);
      await rig.close();
    });

    testWidgets('a Stop after a first push that had nothing to send: the note says that nothing was sent', (
      tester,
    ) async {
      final _Rig rig = await _open(
        tester,
        refs: <RepoRef>[
          RepoRef('beta', on: _onOrigin),
          RepoRef(
            'even',
            on: const <String, OnRemote>{'origin': OnRemote.untrackedEqual, 'upstream': OnRemote.untrackedEqual},
          ),
        ],
      );
      await _tap(tester, 'push-row-bookmark-even-check');
      await stopTooLate(tester, over: rig);
      expect(rig.ran.last, 'jj git push --bookmark even');
      expect(rig.model.phase, PushSheetPhase.done);
      expect(_note(tester), 'Push stopped. Nothing was sent.');
      await rig.close();
    });

    testWidgets('Push again after a stop, and jj refuses to plan: the window no longer says that nothing was sent', (
      tester,
    ) async {
      final _Rig rig = await stopTooLate(tester);
      rig.repo.pushAnswer = (_) => throw const ZanshinFfiException('jj.backend_error', 'No such operation');
      await _tap(tester, 'push-again');
      await tester.pump(const Duration(seconds: 1));
      expect(_id('push-plan-error'), findsOneWidget);
      expect(_id('push-stopped-note'), findsNothing);
      await rig.close();
    });

    testWidgets('jj refuses the first before the network: both rows read "not pushed", and Push again sends both', (
      tester,
    ) async {
      final _Rig rig = await twoPushes(tester);
      rig.repo.answerPush = (_, _) => throw const ZanshinFfiException('jj.git_push_failed', 'remote hung up');
      await _tap(tester, 'push-submit');
      await tester.pump(const Duration(seconds: 1));
      expect(_result(tester), <String>[
        'beta | origin: not pushed',
        'main | origin: not pushed | upstream: not pushed',
      ]);
      expect(_note(tester), 'remote hung up\nNothing was recorded.');
      rig.repo.answerPush = (_, result) => result;
      await _tap(tester, 'push-again');
      await tester.pump(const Duration(seconds: 1));
      expect(rig.ran.skip(1), <String>['jj git push --bookmark main', 'jj git push --remote origin --bookmark beta']);
      await rig.close();
    });

    testWidgets('the footer of the result lists the commands that jj was asked for, and no other', (tester) async {
      const first = 'jj git push --bookmark main';
      const second = 'jj git push --remote origin --bookmark beta';
      GitPushResult failed(GitPushResult result) => pushResult(
        <String, List<PushRef>>{for (final PushRemote remote in result.remotes) remote.name: remote.refs},
        failure: const PushFailure(kind: PushFailureKind.pushError, message: 'Could not resolve host'),
      );
      for (final (String what, PushReply reply, String commands) in <(String, PushReply, String)>[
        ('the first failed', (_, result) => failed(result), first),
        (
          'the second failed',
          (request, result) => request.remotes == null ? result : failed(result),
          '$first\n$second',
        ),
        (
          'jj refused the second before the network',
          (request, result) => request.remotes == null
              ? result
              : throw const ZanshinFfiException('jj.git_push_failed', 'remote hung up'),
          '$first\n$second',
        ),
      ]) {
        final _Rig rig = await twoPushes(tester);
        rig.repo.answerPush = reply;
        await _tap(tester, 'push-submit');
        await tester.pump(const Duration(seconds: 1));
        expect(rig.model.phase, PushSheetPhase.done);
        expect(_command(tester), commands, reason: what);
        await rig.close();
      }
    });

    testWidgets('the change goes with the push to every chosen remote alone; Push again sends the second without it', (
      tester,
    ) async {
      final _Rig rig = await twoPushes(tester);
      await _tap(tester, 'push-change-check');
      expect(_command(tester), 'jj git push --bookmark main --change @\njj git push --remote origin --bookmark beta');
      rig.repo.answerPush = (request, result) =>
          request.remotes == null ? result : throw const ZanshinFfiException('jj.git_push_failed', 'remote hung up');
      await _tap(tester, 'push-submit');
      await tester.pump(const Duration(seconds: 1));
      expect(_result(tester), <String>[
        'beta | origin: not pushed',
        'main | origin: pushed | upstream: pushed',
        'push-ovknlmro | origin: pushed | upstream: pushed',
      ]);
      rig.repo.answerPush = (_, result) => result;
      final int before = rig.ran.length;
      await _tap(tester, 'push-again');
      await tester.pump(const Duration(seconds: 1));
      expect(rig.ran.skip(before), <String>['jj git push --remote origin --bookmark beta']);
      expect(rig.model.closing, isTrue);
      await rig.close();
    });

    /// [twoPushes] with the change as the new bookmark `mine`.
    Future<_Rig> withName(WidgetTester tester) async {
      final _Rig rig = await twoPushes(tester);
      await _tap(tester, 'push-change-check');
      await tester.enterText(
        find.descendant(of: _id('push-change-name'), matching: find.byType(EditableText)),
        'mine',
      );
      await tester.pump(const Duration(seconds: 1));
      return rig;
    }

    testWidgets(
      'upstream refuses the new bookmark of the change, and jj records the rest: Push again sends the bookmark '
      'that exists here now',
      (tester) async {
        final _Rig rig = await withName(tester);
        rig.repo.answerPush = (request, result) => pushResult(
          <String, List<PushRef>>{
            for (final PushRemote remote in result.remotes)
              remote.name: <PushRef>[
                for (final PushRef ref in remote.refs)
                  if (remote.name == 'upstream' && ref.name == 'mine')
                    withStatus(ref, PushRefStatus.remoteRejected)
                  else
                    ref,
              ],
          },
          finished: <String>{'origin', 'upstream'},
          failure: const PushFailure(kind: PushFailureKind.someRefsFailed, message: 'Failed to push some bookmarks'),
          recorded: true,
        );
        await _tap(tester, 'push-submit');
        await tester.pump(const Duration(seconds: 1));
        expect(rig.ran, <String>['jj git push --bookmark main --named mine=@']);
        expect(rig.repo.onRemotes, <String>{'origin main', 'upstream main', 'origin mine'});

        rig.repo.answerPush = (_, result) => result;
        await _tap(tester, 'push-again');
        await tester.pump(const Duration(seconds: 1));
        expect(rig.ran.skip(1), <String>[
          'track mine@upstream',
          'jj git push --bookmark mine',
          'jj git push --remote origin --bookmark beta',
        ]);
        expect(rig.repo.onRemotes, containsAll(<String>['upstream mine', 'origin beta']));
        await rig.close();
      },
    );

    testWidgets('jj refuses the first one, which takes the change: the result has the change under its name, and Push '
        'again sends it as the change', (tester) async {
      final _Rig rig = await withName(tester);
      rig.repo.answerPush = (_, _) => throw const ZanshinFfiException('jj.git_push_failed', 'remote hung up');
      await _tap(tester, 'push-submit');
      await tester.pump(const Duration(seconds: 1));
      expect(_result(tester), contains('mine | origin: not pushed | upstream: not pushed'));
      rig.repo.answerPush = (_, result) => result;
      await _tap(tester, 'push-again');
      await tester.pump(const Duration(seconds: 1));
      expect(rig.ran.skip(1), <String>[
        'jj git push --bookmark main --named mine=@',
        'jj git push --remote origin --bookmark beta',
      ], reason: 'jj recorded nothing, so the bookmark does not exist here');
      await rig.close();
    });

    testWidgets('jj refuses the dry run of the second: its reason stands once, in the footer, not under the name', (
      tester,
    ) async {
      final _Rig rig = await _open(tester);
      final PushAnswer plans = rig.repo.pushAnswer;
      rig.repo.pushAnswer = (request) => request.remotes != null
          ? throw const ZanshinFfiException('jj.backend_error', 'No such operation')
          : plans(request);
      await _tap(tester, 'push-row-bookmark-docs-check');
      await _tap(tester, 'push-change-check');
      await tester.enterText(
        find.descendant(of: _id('push-change-name'), matching: find.byType(EditableText)),
        'mine',
      );
      await tester.pump(const Duration(seconds: 1));
      expect(_command(tester), startsWith('jj git push --bookmark main --named mine=@\n'));
      expect(find.textContaining('No such operation'), findsOneWidget);
      expect(
        find.descendant(of: _id('push-change'), matching: find.textContaining('No such operation')),
        findsNothing,
      );
      await rig.close();
    });

    testWidgets('a pushed bookmark that stays listed, as the other remote does not have it: Push again sends only the '
        'rest', (tester) async {
      final _Rig rig = await _open(
        tester,
        refs: <RepoRef>[
          RepoRef('beta', on: _onOrigin),
          RepoRef('docs', on: _onBoth),
          RepoRef('zeta', on: const <String, OnRemote>{'upstream': OnRemote.older}),
        ],
      );
      // `beta` ticked by hand too: then only the plans tell that nobody chose it for upstream.
      for (final box in <String>['push-row-bookmark-docs-check', _beta, _beta]) {
        await _tap(tester, box);
      }
      const second = 'jj git push --remote upstream --bookmark zeta';
      expect(_command(tester), 'jj git push --remote origin --bookmark beta\n$second');
      expect(rig.model.emptyRemotes, isEmpty, reason: 'each remote gets one of them');
      rig.repo.answerPush = (request, result) => request.bookmarks.contains('beta')
          ? result
          : throw const ZanshinFfiException('jj.git_push_failed', 'remote hung up');
      await _tap(tester, 'push-submit');
      await tester.pump(const Duration(seconds: 1));
      rig.repo.answerPush = (_, result) => result;
      final int before = rig.ran.length;
      await _tap(tester, 'push-again');
      await tester.pump(const Duration(seconds: 1));
      expect(rig.ran.skip(before), <String>[second]);
      expect(rig.repo.onRemotes, <String>{'origin beta', 'upstream zeta'});
      await rig.close();
    });
  });

  group('git fails at a remote', () {
    const said =
        'Git process failed: External git program failed:\n'
        'ssh: Could not resolve hostname git.example.com\n'
        'fatal: Could not read from remote repository.\n'
        '\n'
        'Please make sure you have the correct access rights\n'
        'and the repository exists.';

    /// The note after a push of `main` to [remotes], which git fails at [at] with [message].
    Future<String> noteAfter(
      WidgetTester tester, {
      required List<String> remotes,
      required String at,
      required String message,
      String? hint,
    }) async {
      final _Rig rig = await _open(
        tester,
        remotes: remotes,
        refs: <RepoRef>[
          RepoRef('main', on: <String, OnRemote>{for (final remote in remotes) remote: OnRemote.older}),
        ],
      );
      final Set<String> finished = remotes.takeWhile((remote) => remote != at).toSet();
      rig.repo.answerPush = (_, result) => pushResult(
        <String, List<PushRef>>{
          for (final PushRemote remote in result.remotes)
            remote.name: <PushRef>[
              for (final PushRef ref in remote.refs)
                withStatus(ref, finished.contains(remote.name) ? PushRefStatus.pushed : PushRefStatus.notReached),
            ],
        },
        finished: finished,
        stoppedAt: at,
        failure: PushFailure(kind: PushFailureKind.pushError, message: message, hint: hint),
      );
      await _tap(tester, 'push-submit');
      await tester.pump(const Duration(seconds: 1));
      final String note = _note(tester);
      await rig.close();
      return note;
    }

    for (final (String what, String ending, String? hint) in <(String, String, String?)>[
      ('a line break', '\n', null),
      ('two line breaks', '\n\n', null),
      ('a line break, and jj has a hint', '\n', 'Run `jj git remote rename` to give a different name.'),
    ]) {
      testWidgets("git's text ends with $what: no empty line follows it, and its own lines stay", (tester) async {
        expect(
          await noteAfter(
            tester,
            remotes: <String>['origin', 'upstream'],
            at: 'origin',
            message: '$said$ending',
            hint: hint,
          ),
          <String>[
            said,
            ?hint,
            'The push stopped at origin. Nothing was pushed.',
            'Nothing was recorded.',
          ].join('\n'),
        );
      });
    }

    for (final (List<String> remotes, String sentence) in <(List<String>, String)>[
      (<String>['origin', 'upstream'], 'The push stopped at upstream. The push to origin is done.'),
      (<String>['origin', 'github', 'mirror'], 'The push stopped at mirror. The pushes to origin and github are done.'),
    ]) {
      testWidgets('the last one of ${remotes.length}: the note names those before it', (tester) async {
        expect(
          await noteAfter(tester, remotes: remotes, at: remotes.last, message: said),
          '$said\n$sentence\nNothing was recorded.',
        );
      });
    }
  });

  testWidgets('a mode that sends a bookmark to one of two remotes that have it: the other line reads "not sent"', (
    tester,
  ) async {
    final _Rig rig = await _open(
      tester,
      refs: <RepoRef>[
        RepoRef('docs', on: _onBoth),
        RepoRef('main', on: _onBoth, outside: <String>{'upstream'}),
      ],
    );
    expect(_box(tester, 'push-row-bookmark-main-check').value, isTrue);
    expect(_pill(tester, 'push-row-bookmark-main', 'upstream'), 'not sent');
    expect(_pill(tester, 'push-row-bookmark-main', 'origin'), isNull);
    await _tap(tester, 'push-row-bookmark-docs-check');
    expect(_pill(tester, 'push-row-bookmark-main', 'upstream'), isNull, reason: 'by hand it goes to both');
    expect(_command(tester), 'jj git push --bookmark main');
    await rig.close();
  });

  for (final PushRefKind kind in PushRefKind.values) {
    testWidgets('an untracked ${kind.name} that is conflicted on upstream: the row offers a Fetch from there, not '
        "jj's hint to track it, and the Fetch reads the rows again", (tester) async {
      final _Rig rig = await _open(
        tester,
        refs: <RepoRef>[
          RepoRef(
            'fix',
            kind: kind,
            on: <String, OnRemote>{'origin': OnRemote.older, 'upstream': OnRemote.untrackedConflicted},
          ),
        ],
      );
      final row = 'push-row-${kind.name}-fix';
      expect(_box(tester, '$row-check'), (value: true, enabled: true), reason: 'jj git push sends it to origin');
      expect(
        find.descendant(
          of: _id(row),
          matching: find.text('upstream’s fix moved two ways since your last fetch. Fetching brings it up to date.'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Non-tracking'), findsNothing, reason: "not jj's hint to track it");
      expect(find.textContaining('Track'), findsOneWidget, reason: 'the mode chip alone');
      final fix = 'push-fix-${kind.name}-fix';
      expect(_tip(tester, _id(fix)).$2, 'jj git fetch --remote upstream');
      final Map<String, Rect> before = _rows(tester);
      await _tap(tester, '$row-check');
      expect(_box(tester, '$row-check'), (value: false, enabled: false));
      expect(
        tester.widget<ZsCheckbox>(_checkbox('$row-check')).disabledReason,
        'upstream’s fix moved two ways since your last fetch. Fetching brings it up to date.',
      );
      expect(_rows(tester), before);

      final int sent = rig.repo.log.length;
      await _tap(tester, fix);
      await tester.pump(const Duration(seconds: 1));
      expect(rig.repo.log[sent], 'fetch upstream');
      expect(rig.repo.log.skip(sent + 1), contains('jj git push --dry-run'), reason: 'the rows are read again');
      await rig.close();
    });
  }
}

const _onOrigin = <String, OnRemote>{'origin': OnRemote.older};
const _onBoth = <String, OnRemote>{'origin': OnRemote.older, 'upstream': OnRemote.older};
final PushCommitRejection _undescribed = rejected(<PushRejectReason>[PushRejectReason.noDescription]);

/// The Push window's content over a [PushRepo].
class _Rig {
  _Rig(this.tester, this.repo, this.model);

  final WidgetTester tester;
  final PushRepo repo;
  final PushSheetModel model;

  /// The tracks and the pushes that ran, in order.
  List<String> get ran => <String>[
    for (final String entry in repo.log)
      if (!entry.endsWith('--dry-run') && (entry.startsWith('track') || entry.startsWith('jj git push'))) entry,
  ];

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    model.dispose();
  }
}

/// The window [width] wide over a repository with [refs]: by default `beta` on origin alone, `docs` and `main` on both,
/// all moved since. With [shows] its dry runs have answered.
Future<_Rig> _open(
  WidgetTester tester, {
  List<RepoRef>? refs,
  List<String> remotes = const <String>['origin', 'upstream'],
  ValueChanged<PushRepo>? configure,
  double width = 700,
  bool shows = true,
}) async {
  useShellWindow(tester);
  final repo = PushRepo(
    refs ??
        <RepoRef>[
          RepoRef('beta', on: _onOrigin),
          RepoRef('docs', on: _onBoth),
          RepoRef('main', on: _onBoth),
        ],
    remotes: remotes,
  );
  configure?.call(repo);
  final model = PushSheetModel(
    sync: repo,
    change: (shown: const ZsChangeId('@'), rev: '@'),
    onPushed: (_) {},
    fetch: ({remotes}) async => await repo.fetch(remotes: remotes).result,
  );
  await tester.pumpWidget(
    shellHost(
      Center(
        child: SizedBox(
          width: width,
          height: 760,
          child: PushSheet(model: model),
        ),
      ),
    ),
  );
  unawaited(model.load());
  for (var i = 0; i < 8; i++) {
    await tester.pump();
  }
  await tester.pump(const Duration(seconds: 1));
  expect(model.ready, shows);
  return _Rig(tester, repo, model);
}

Finder _id(String identifier) => find.bySemanticsIdentifier(identifier);

Finder _checkbox(String identifier) =>
    find.byWidgetPredicate((widget) => widget is ZsCheckbox && widget.identifier == identifier);

/// Taps [identifier] and lets its dry run answer.
Future<void> _tap(WidgetTester tester, String identifier) async {
  await tester.tap(_id(identifier));
  for (var i = 0; i < 6; i++) {
    await tester.pump();
  }
}

/// What the checkbox [identifier] shows, and whether it takes a click.
({bool? value, bool enabled}) _box(WidgetTester tester, String identifier) {
  final ZsCheckbox box = tester.widget<ZsCheckbox>(_checkbox(identifier));
  return (value: box.value, enabled: box.onChanged != null && box.disabledReason == null);
}

bool _enabled(WidgetTester tester, String identifier) =>
    tester
        .widget<ZsButton>(find.byWidgetPredicate((widget) => widget is ZsButton && widget.identifier == identifier))
        .onPressed !=
    null;

/// The identifier of the button that has the focus.
String? _focused(WidgetTester tester) => tester
    .widgetList<ZsButton>(find.byType(ZsButton))
    .where((button) => button.focusNode?.hasPrimaryFocus ?? false)
    .firstOrNull
    ?.identifier;

/// The footer's commands, a line each.
String? _command(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey<String>('push-command-text'))).data;

/// The message and the command of the tooltip around [child].
(String, String?) _tip(WidgetTester tester, Finder child) {
  final ZsTooltip tooltip = tester.widget<ZsTooltip>(
    find.ancestor(of: child, matching: find.byType(ZsTooltip)).first,
  );
  return (tooltip.message, tooltip.cmd);
}

/// The messages of the tooltip bubbles that show.
List<String> _bubbles(WidgetTester tester) => <String>[
  for (final ZsTooltipBubble bubble in tester.widgetList<ZsTooltipBubble>(find.byType(ZsTooltipBubble))) bubble.message,
];

/// The place of every row, by its identifier.
Map<String, Rect> _rows(WidgetTester tester) => <String, Rect>{
  for (final Element element
      in find
          .byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                RegExp(r'^push-row-(bookmark|tag)-\w+$').hasMatch(widget.properties.identifier ?? ''),
          )
          .evaluate())
    (element.widget as Semantics).properties.identifier!: tester.getRect(find.byElementPredicate((e) => e == element)),
};

/// Where the text of each line with an id stands: by the row's name below [prefix], and the line.
Map<String, Offset> _ids(WidgetTester tester, String prefix) => <String, Offset>{
  for (final row in <String>['beta', 'docs', 'main'])
    for (final (int i, Element line)
        in find
            .descendant(of: _id('$prefix-$row'), matching: find.byType(RichText))
            .evaluate()
            .where((element) => (element.widget as RichText).text.toPlainText().contains('b' * 12))
            .indexed)
      '$row $i': tester.getTopLeft(find.byElementPredicate((e) => e == line)),
};

/// The left edge of every remote name and id in the rows below [prefix], a row per [OnRemote] state: `<state> <remote>`
/// and `<state> <remote> <id>`.
Map<String, double> _lefts(WidgetTester tester, String prefix) {
  final lefts = <String, double>{};
  for (final OnRemote state in OnRemote.values) {
    String? remote;
    for (final RenderParagraph paragraph in tester.renderObjectList<RenderParagraph>(
      find.descendant(of: _id('$prefix-${state.name}'), matching: find.byType(RichText)),
    )) {
      final String text = paragraph.text.toPlainText();
      if (text == 'origin' || text == 'upstream') {
        remote = text;
        lefts['${state.name} $remote'] = paragraph.localToGlobal(Offset.zero).dx;
      }
      for (final id in <String>['k' * 8, 'a' * 12, 'l' * 8, 'b' * 12]) {
        final int at = text.indexOf(id);
        if (at >= 0) {
          final TextBox box = paragraph
              .getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + id.length))
              .first;
          lefts['${state.name} $remote $id'] = paragraph.localToGlobal(Offset(box.left, 0)).dx;
        }
      }
    }
  }
  return lefts;
}

/// The colour of the line of [row] that starts with [start].
Color? _lineColor(WidgetTester tester, String row, String start) => tester
    .widgetList<Text>(find.descendant(of: _id(row), matching: find.byType(Text)))
    .firstWhere((text) => (text.textSpan?.toPlainText() ?? '').startsWith(start))
    .style
    ?.color;

/// The texts of [row], without the joiners and no-break spaces of its ids.
List<String> _texts(WidgetTester tester, String row) => <String>[
  for (final RichText text in tester.widgetList<RichText>(
    find.descendant(of: _id(row), matching: find.byType(RichText)),
  ))
    text.text.toPlainText(),
];

const _pills = <String>{'not sent', 'refused', 'behind', 'diverged', _off, _on, 'pushed', 'not pushed'};

/// The text at the right of [remote]'s line in [row]; null when it has none.
String? _pill(WidgetTester tester, String row, String remote) {
  final List<String> texts = _texts(tester, row);
  return texts
      .skip(texts.indexOf(remote) + 1)
      .takeWhile((text) => text != 'origin' && text != 'upstream')
      .where(_pills.contains)
      .firstOrNull;
}

/// The result view, a row per bookmark: `<name> | <remote>: <what became of it> | …`.
List<String> _result(WidgetTester tester) => <String>[
  for (final name in <String>['beta', 'docs', 'main', 'mine', 'push-ovknlmro'])
    if (_id('push-result-bookmark-$name').evaluate().isNotEmpty)
      <String>[
        name,
        for (final remote in <String>['origin', 'upstream'])
          if (_texts(tester, 'push-result-bookmark-$name').contains(remote))
            '$remote: ${_pill(tester, 'push-result-bookmark-$name', remote)}',
      ].join(' | '),
];

/// The note over the result.
String _note(WidgetTester tester) =>
    tester.widget<Text>(find.descendant(of: _id('push-done-note'), matching: find.byType(Text)).first).data!;
