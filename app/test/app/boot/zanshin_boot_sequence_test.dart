// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zanshin/src/app/boot/boot_failure.dart';
import 'package:zanshin/src/app/boot/boot_module.dart';
import 'package:zanshin/src/app/boot/splash_card.dart';
import 'package:zanshin/src/app/boot/splash_card_body.dart';
import 'package:zanshin/src/app/boot/zanshin_boot_sequence.dart';
import 'package:zanshin/src/l10n/strings.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

/// Stands in for the app widget the boot function answers.
class AppMarker extends StatelessWidget {
  const AppMarker({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Records the window calls the sequence makes, in order.
///
/// The real host is the only thing that touches `runWidget` and the macOS
/// window controllers, none of which a widget test can reach — the interface
/// exists so the sequencing can be tested without them.
class FakeBootWindowHost implements BootWindowHost {
  FakeBootWindowHost({this.failOnOpenMain = false, this.failOnOpenSplash = false});

  /// Stands in for a window layer that cannot open a window at all.
  final bool failOnOpenMain;

  /// Stands in for a window layer that cannot open the splash window.
  final bool failOnOpenSplash;

  final calls = <String>[];

  /// What [openMain] or [openProjects] was handed.
  Widget? content;

  /// What [dismissSplash] was handed.
  Duration? fade;

  /// The listenables the splash card would have been built with.
  ValueListenable<String>? status;
  ValueListenable<SplashVersion?>? version;

  @override
  Future<void> openSplash({
    required ValueListenable<String> status,
    required ValueListenable<SplashVersion?> version,
  }) async {
    this.status = status;
    this.version = version;
    calls.add('splash');
    if (failOnOpenSplash) {
      throw StateError('the engine refused the splash window');
    }
  }

  @override
  Future<void> openMain(Widget content) async {
    this.content = content;
    calls.add('main');
    if (failOnOpenMain) {
      throw StateError('the engine refused the window');
    }
  }

  @override
  Future<void> openProjects(Widget content) async {
    this.content = content;
    calls.add('projects');
  }

  @override
  Future<void> dismissSplash(Duration fade) async {
    this.fade = fade;
    calls.add('dismiss');
  }
}

/// One fake-clock tick, for the timing tests' off-by-one edges.
const _tick = Duration(milliseconds: 1);

// The design grid the footer is asserted against: the 620 x 400 card of
// a50688f ("update Splash Screen"), which superseded `SPLASH-SPEC.md` § 1's
// 560 x 320 one.
const double _cardPadding = 36;
const double _statusRight = 584;
const double _footerBaseline = 370;
const double _dotGap = 11;
const double _dotY = 366;
const _litDot = Color(0xFFF4CF80);
const _divider = Color(0x14FFFFFF);

void main() {
  /// Starts a sequence whose boot function answers the first window once [app] completes, on an otherwise empty tree.
  Future<FakeBootWindowHost> startSequence(WidgetTester tester, {required Completer<Widget> app}) async {
    await tester.pumpWidget(const SizedBox.shrink());
    final host = FakeBootWindowHost();
    unawaited(ZanshinBootSequence(host: host).run((_) async => BootFirstWindow(content: await app.future)));
    return host;
  }

  /// Runs the microtasks a just-completed boot step queued, without moving the
  /// fake clock.
  Future<void> flush(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
  }

  testWidgets('a fast boot opens the main window as the only window', (tester) async {
    final app = Completer<Widget>();
    final FakeBootWindowHost host = await startSequence(tester, app: app);

    expect(host.calls, isEmpty);

    app.complete(const AppMarker());
    await flush(tester);

    expect(host.calls, <String>['main']);
    expect(host.content, isA<AppMarker>());
  });

  /// Starts a sequence whose boot function answers [first] at once, on an otherwise empty tree.
  Future<FakeBootWindowHost> startWith(WidgetTester tester, BootFirstWindow first) async {
    await tester.pumpWidget(const SizedBox.shrink());
    final host = FakeBootWindowHost();
    unawaited(ZanshinBootSequence(host: host).run((_) async => first));
    return host;
  }

  testWidgets('with nothing to reopen the first window is Projects, and onShown runs once it is up', (tester) async {
    late FakeBootWindowHost host;
    host = await startWith(
      tester,
      BootFirstWindow(
        content: const AppMarker(),
        kind: BootWindowKind.projects,
        onShown: () async => host.calls.add('shown'),
      ),
    );
    await flush(tester);

    expect(host.calls, <String>['projects', 'shown']);
    expect(host.content, isA<AppMarker>());
  });

  testWidgets("the project window's onShown runs after the splash is gone", (tester) async {
    final app = Completer<Widget>();
    await tester.pumpWidget(const SizedBox.shrink());
    final host = FakeBootWindowHost();
    unawaited(
      ZanshinBootSequence(host: host).run(
        (_) async => BootFirstWindow(content: await app.future, onShown: () async => host.calls.add('shown')),
      ),
    );

    await tester.pump(splashIndicatorDelay + splashIndicatorMinShow + _tick);
    app.complete(const AppMarker());
    await flush(tester);

    expect(host.calls, <String>['splash', 'main', 'dismiss', 'shown']);
  });

  testWidgets('a failing onShown is logged at SEVERE and leaves the window', (tester) async {
    final records = <LogRecord>[];
    final StreamSubscription<LogRecord> logs = Logger.root.onRecord.listen(records.add);
    addTearDown(logs.cancel);
    final FakeBootWindowHost host = await startWith(
      tester,
      BootFirstWindow(content: const AppMarker(), onShown: () async => throw StateError('no window to switch to')),
    );
    await flush(tester);

    expect(host.calls, <String>['main']);
    expect(
      records,
      contains(
        isA<LogRecord>()
            .having((r) => r.level, 'level', Level.SEVERE)
            .having((r) => r.error, 'error', isA<StateError>()),
      ),
    );
  });

  testWidgets('the splash appears after the indicator delay and the main window waits out its minimum show', (
    tester,
  ) async {
    final app = Completer<Widget>();
    final FakeBootWindowHost host = await startSequence(tester, app: app);

    await tester.pump(splashIndicatorDelay - _tick);
    expect(host.calls, isEmpty);

    await tester.pump(_tick); // t = delay
    expect(host.calls, <String>['splash']);

    await tester.pump(const Duration(milliseconds: 100));
    app.complete(const AppMarker());
    await flush(tester);
    // The boot is done, but the splash has not had its minimum yet.
    expect(host.calls, <String>['splash']);

    await tester.pump(splashIndicatorMinShow - const Duration(milliseconds: 101));
    expect(host.calls, <String>['splash']);

    await tester.pump(_tick); // t = delay + minShow
    await flush(tester);
    expect(host.calls, <String>['splash', 'main', 'dismiss']);
    expect(host.content, isA<AppMarker>());
    expect(host.fade, splashFadeOut);
    // No package-info platform channel in a widget test: the footer stays
    // empty and the boot runs to its end regardless.
    expect(host.version!.value, isNull);
  });

  testWidgets('a boot that outlasts the minimum show opens the main window right away', (tester) async {
    final app = Completer<Widget>();
    final FakeBootWindowHost host = await startSequence(tester, app: app);

    await tester.pump(splashIndicatorDelay + splashIndicatorMinShow + _tick);
    expect(host.calls, <String>['splash']);

    app.complete(const AppMarker());
    await flush(tester);

    expect(host.calls, <String>['splash', 'main', 'dismiss']);
  });

  testWidgets('a boot that fails before the delay opens the main window with the failure page', (tester) async {
    final records = <LogRecord>[];
    final StreamSubscription<LogRecord> logs = Logger.root.onRecord.listen(records.add);
    addTearDown(logs.cancel);
    final app = Completer<Widget>();
    final FakeBootWindowHost host = await startSequence(tester, app: app);

    // Let the boot reach the app step first: an error completed before
    // anything awaits it would count as unhandled.
    await flush(tester);
    app.completeError(StateError('worker refused to start'));
    await flush(tester);

    expect(host.calls, <String>['main']);
    expect(host.content, isA<BootFailure>());
    expect(
      records,
      contains(
        isA<LogRecord>()
            .having((r) => r.level, 'level', Level.SEVERE)
            .having((r) => r.loggerName, 'loggerName', 'zanshin.bootstrap')
            .having((r) => r.error, 'error', isA<StateError>()),
      ),
    );
  });

  testWidgets('a boot that fails after the splash still honours the minimum show', (tester) async {
    final app = Completer<Widget>();
    final FakeBootWindowHost host = await startSequence(tester, app: app);

    await tester.pump(splashIndicatorDelay + const Duration(milliseconds: 100));
    expect(host.calls, <String>['splash']);

    app.completeError(StateError('worker refused to start'));
    await flush(tester);
    expect(host.calls, <String>['splash']);

    await tester.pump(splashIndicatorMinShow - const Duration(milliseconds: 100));
    await flush(tester);

    expect(host.calls, <String>['splash', 'main', 'dismiss']);
    expect(host.content, isA<BootFailure>());
  });

  /// Starts a sequence whose boot function runs [boot] until [failure] completes, then throws it, on an otherwise
  /// empty tree; records the log.
  Future<(FakeBootWindowHost, List<LogRecord>)> startFailing(
    WidgetTester tester,
    Completer<Object> failure, {
    ValueChanged<BootProgress>? boot,
  }) async {
    final records = <LogRecord>[];
    final StreamSubscription<LogRecord> logs = Logger.root.onRecord.listen(records.add);
    addTearDown(logs.cancel);
    await tester.pumpWidget(const SizedBox.shrink());
    final host = FakeBootWindowHost();
    unawaited(
      ZanshinBootSequence(host: host).run((progress) async {
        boot?.call(progress);
        throw await failure.future;
      }),
    );
    return (host, records);
  }

  Matcher severeFailureOf<T>() => contains(
    isA<LogRecord>()
        .having((r) => r.level, 'level', Level.SEVERE)
        .having((r) => r.loggerName, 'loggerName', 'zanshin.bootstrap')
        .having((r) => r.error, 'error', isA<T>()),
  );

  testWidgets('a late failure shows the failure page in the theme the boot reported, and logs it at SEVERE', (
    tester,
  ) async {
    final failure = Completer<Object>();
    final (FakeBootWindowHost host, List<LogRecord> records) = await startFailing(
      tester,
      failure,
      boot: (progress) => progress.persistedTheme = ThemeMode.dark,
    );

    await flush(tester);
    failure.complete(StateError('worker refused to start'));
    await flush(tester);

    expect(host.calls, <String>['main']);
    expect((host.content! as BootFailure).mode, ThemeMode.dark);
    expect(records, severeFailureOf<StateError>());
  });

  testWidgets('an early failure, before any theme was reported, shows the failure page following the system', (
    tester,
  ) async {
    final failure = Completer<Object>();
    final (FakeBootWindowHost host, List<LogRecord> records) = await startFailing(tester, failure);

    await flush(tester);
    failure.complete(const FileSystemException('unreadable'));
    await flush(tester);

    expect(host.calls, <String>['main']);
    expect((host.content! as BootFailure).mode, ThemeMode.system);
    expect(records, severeFailureOf<FileSystemException>());
  });

  testWidgets('with reduced motion the splash still fades out: the cross-fade is opacity', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final app = Completer<Widget>();
    final FakeBootWindowHost host = await startSequence(tester, app: app);

    await tester.pump(splashIndicatorDelay + splashIndicatorMinShow + _tick);
    app.complete(const AppMarker());
    await flush(tester);

    expect(host.calls, <String>['splash', 'main', 'dismiss']);
    expect(host.fade, splashFadeOut);
  });

  testWidgets('a host that cannot open a window logs at SEVERE and still finishes the boot', (tester) async {
    final records = <LogRecord>[];
    final StreamSubscription<LogRecord> logs = Logger.root.onRecord.listen(records.add);
    addTearDown(logs.cancel);
    final app = Completer<Widget>();
    await tester.pumpWidget(const SizedBox.shrink());
    final host = FakeBootWindowHost(failOnOpenMain: true);
    var finished = false;
    unawaited(
      ZanshinBootSequence(
        host: host,
      ).run((_) async => BootFirstWindow(content: await app.future)).then((_) => finished = true),
    );

    app.complete(const AppMarker());
    await flush(tester);

    // `main` awaits run(); a host error must not leave it hanging with no
    // window and — AppKit no longer quitting on the last one — no way out.
    expect(host.calls, <String>['main']);
    expect(finished, isTrue);
    expect(
      records,
      contains(
        isA<LogRecord>()
            .having((r) => r.level, 'level', Level.SEVERE)
            .having((r) => r.loggerName, 'loggerName', 'zanshin.bootstrap')
            .having((r) => r.error, 'error', isA<StateError>()),
      ),
    );
  });

  /// Starts a slow boot on [host] that answers [app] (with [onShown]) once it completes; records the log; [finished]
  /// turns true when the sequence's run completes.
  Future<List<LogRecord>> startSlow(
    WidgetTester tester,
    FakeBootWindowHost host,
    Completer<Widget> app,
    ValueChanged<bool> finished, {
    AsyncCallback? onShown,
  }) async {
    final records = <LogRecord>[];
    final StreamSubscription<LogRecord> logs = Logger.root.onRecord.listen(records.add);
    addTearDown(logs.cancel);
    await tester.pumpWidget(const SizedBox.shrink());
    unawaited(
      ZanshinBootSequence(host: host)
          .run((_) async => BootFirstWindow(content: await app.future, onShown: onShown))
          .then((_) => finished(true)),
    );
    return records;
  }

  testWidgets('a splash window that cannot open is logged at SEVERE; the main window still opens, nothing dismissed', (
    tester,
  ) async {
    final host = FakeBootWindowHost(failOnOpenSplash: true);
    final app = Completer<Widget>();
    var finished = false;
    final List<LogRecord> records = await startSlow(tester, host, app, (done) => finished = done);

    await tester.pump(splashIndicatorDelay + splashIndicatorMinShow + _tick);
    app.complete(const AppMarker());
    await flush(tester);

    expect(host.calls, <String>['splash', 'main']);
    expect(finished, isTrue);
    expect(records, severeFailureOf<StateError>());
  });

  testWidgets('a main window that cannot open still dismisses the splash that came up; onShown does not run', (
    tester,
  ) async {
    final host = FakeBootWindowHost(failOnOpenMain: true);
    final app = Completer<Widget>();
    var finished = false;
    final List<LogRecord> records = await startSlow(
      tester,
      host,
      app,
      (done) => finished = done,
      onShown: () async => host.calls.add('shown'),
    );

    await tester.pump(splashIndicatorDelay + splashIndicatorMinShow + _tick);
    app.complete(const AppMarker());
    await flush(tester);

    expect(host.calls, <String>['splash', 'main', 'dismiss']);
    expect(finished, isTrue);
    expect(records, severeFailureOf<StateError>());
  });

  test('a splash that came up stays at least one second', () {
    expect(splashIndicatorMinShow, const Duration(seconds: 1));
  });

  testWidgets('the boot steps show up in the splash status line, and a failure leaves the last one standing', (
    tester,
  ) async {
    final step = Completer<void>();
    final failure = Completer<Object>();
    await tester.pumpWidget(const SizedBox.shrink());
    final host = FakeBootWindowHost();
    final sequence = ZanshinBootSequence(host: host);
    final seen = <String>[];
    sequence.status.addListener(() => seen.add(sequence.status.value));

    unawaited(
      sequence.run((progress) async {
        progress.log('Loading settings…');
        await step.future;
        progress.log('Starting Zanshin…');
        throw await failure.future;
      }),
    );
    step.complete();
    await flush(tester);
    failure.complete(StateError('worker refused to start'));
    await flush(tester);

    expect(seen, <String>['Loading settings…', 'Starting Zanshin…']);
    expect(sequence.status.value, 'Starting Zanshin…');
    expect(host.content, isA<BootFailure>());
  });

  testWidgets("over loadBootValues the splash status shows the boot's lines and a failure page its persisted theme", (
    tester,
  ) async {
    final Directory dir = (await tester.runAsync(() => Directory.systemTemp.createTemp('zanshin_boot_sequence_test')))!;
    addTearDown(() => dir.deleteSync(recursive: true));
    final SettingsStore store = (await tester.runAsync(() async {
      final file = File('${dir.path}/settings.json');
      await file.writeAsString('{"appearance": {"themeMode": "dark"}}');
      return SettingsStore.load(file);
    }))!;
    final shell = Completer<void>();
    await tester.pumpWidget(const SizedBox.shrink());
    final host = FakeBootWindowHost();
    final sequence = ZanshinBootSequence(host: host);
    final seen = <String>[];
    sequence.status.addListener(() => seen.add(sequence.status.value));
    var workerStarted = false;

    unawaited(
      sequence.run((progress) async {
        await loadBootValues(
          progress,
          openSettings: () async => store,
          adoptShellEnvironment: () => shell.future,
          // Never needed: the shell fails first.
          loadIcons: () => Completer<IconRegistry>().future,
          startWorker: () async {
            workerStarted = true;
            throw StateError('no worker in this test');
          },
        );
        return const BootFirstWindow(content: AppMarker());
      }),
    );
    await flush(tester);
    shell.completeError(StateError('the shell environment broke'));
    await flush(tester);

    expect(seen, <String>['Loading settings…', 'Reading the shell environment…']);
    expect(workerStarted, isFalse);
    expect(host.calls, <String>['main']);
    expect((host.content! as BootFailure).mode, ThemeMode.dark);
  });

  testWidgets('the splash card lays its footer out on the design grid', (tester) async {
    await _pumpCard(tester, status: 'Loading settings…', version: (version: '2026.9.1', build: '1'));

    final Finder versionLine = find.byKey(splashVersionKey);
    final Finder statusLine = find.byKey(splashStatusKey);
    expect(tester.getSize(find.byType(SplashCardBody)), splashWindowSize);
    final Offset versionTopLeft = tester.getTopLeft(versionLine);
    expect(versionTopLeft.dx, _cardPadding);
    expect(tester.getTopRight(statusLine).dx, _statusRight);
    expect(
      versionTopLeft.dy,
      closeTo(_topForBaseline(const TextSpan(text: '2026.9.1 · Build 1', style: splashVersionStyle)), 0.01),
    );
    expect(
      tester.getTopLeft(statusLine).dy,
      closeTo(_topForBaseline(const TextSpan(text: 'Loading settings…', style: splashStatusStyle)), 0.01),
    );

    // The dot hangs off the left edge of the status box, wherever that lands.
    final double statusLeft =
        _statusRight - _widthOf(const TextSpan(text: 'Loading settings…', style: splashStatusStyle));
    expect(
      find.byType(SplashCardBody),
      paints
        ..circle(x: statusLeft - _dotGap, y: _dotY, radius: 6)
        ..circle(x: statusLeft - _dotGap, y: _dotY, radius: 3),
    );

    // The version line is two spans: the version, then the dimmer build.
    final versionSpan = tester.widget<RichText>(versionLine).text as TextSpan;
    expect(versionSpan.style, splashVersionStyle);
    expect(versionSpan.style?.color, const Color(0xFFE7DCC4));
    expect(versionSpan.style?.fontFamily, ZsType.monoFamily);
    expect(versionSpan.style?.fontSize, 13);
    final List<InlineSpan> parts = versionSpan.children!;
    expect((parts.first as TextSpan).text, '2026.9.1');
    expect((parts.first as TextSpan).style, isNull);
    expect((parts[1] as TextSpan).text, ' · Build 1');
    expect((parts[1] as TextSpan).style?.color, const Color(0xFF8792B4));
  });

  testWidgets('the status line follows its listenable and stays right-aligned', (tester) async {
    final status = ValueNotifier<String>('Loading settings…');
    addTearDown(status.dispose);
    final version = ValueNotifier<SplashVersion?>(null);
    addTearDown(version.dispose);
    final reduceMotion = ValueNotifier<bool>(false);
    addTearDown(reduceMotion.dispose);
    await _pumpCardWith(tester, status: status, version: version, reduceMotion: reduceMotion);

    status.value = 'Starting Zanshin…';
    await tester.pump();

    expect(_statusText(tester), 'Starting Zanshin…');
    expect(tester.getTopRight(find.byKey(splashStatusKey)).dx, _statusRight);
  });

  testWidgets('an empty status and an unknown version still paint the card', (tester) async {
    await _pumpCard(tester, status: '', version: null);

    expect(tester.takeException(), isNull);
    expect(_statusText(tester), isEmpty);
    final Finder statusLine = find.byKey(splashStatusKey);
    expect(tester.getSize(statusLine).width, 0);
    expect(tester.getTopRight(statusLine).dx, _statusRight);
    expect(tester.getSize(find.byKey(splashVersionKey)).width, 0);
    // The dot hangs off the status box, so a zero-width one still places it.
    expect(
      find.byType(SplashCardBody),
      paints
        ..circle(x: _statusRight - _dotGap, y: _dotY, radius: 6)
        ..circle(x: _statusRight - _dotGap, y: _dotY, radius: 3),
    );
  });

  testWidgets('the splash card runs a ticker, and schedules nothing at all when the shell reports reduce motion', (
    tester,
  ) async {
    await _pumpCard(tester, status: 'Loading settings…', version: null);
    final int callbacksAnimated = SchedulerBinding.instance.transientCallbackCount;
    expect(callbacksAnimated, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpCard(tester, status: 'Loading settings…', version: null, reduceMotion: true);

    final int callbacksReduced = SchedulerBinding.instance.transientCallbackCount;
    expect(callbacksReduced, 0);
    // Frozen means lit: the dot keeps the full opacity its pulse peaks at.
    expect(
      find.byType(SplashCardBody),
      paints
        ..circle(radius: 6)
        ..circle(radius: 3, color: _litDot),
    );
  });

  testWidgets('reduced motion switched on under a card that is already up stops its ticker', (tester) async {
    final status = ValueNotifier<String>('Loading settings…');
    addTearDown(status.dispose);
    final version = ValueNotifier<SplashVersion?>(null);
    addTearDown(version.dispose);
    final reduceMotion = ValueNotifier<bool>(false);
    addTearDown(reduceMotion.dispose);
    await _pumpCardWith(tester, status: status, version: version, reduceMotion: reduceMotion);
    final int callbacksAnimated = SchedulerBinding.instance.transientCallbackCount;
    expect(callbacksAnimated, 1);

    reduceMotion.value = true;
    await tester.pump();

    // Reaches the mounted render box through `set animate`, not a fresh one.
    final int callbacksReduced = SchedulerBinding.instance.transientCallbackCount;
    expect(callbacksReduced, 0);
    expect(
      find.byType(SplashCardBody),
      paints
        ..circle(radius: 6)
        ..circle(radius: 3, color: _litDot),
    );
  });

  testWidgets('the splash card stays dark under a light platform brightness', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    // Reduce motion pins the dot's pulse, so its colour is the design's, not a phase of it.
    await _pumpCard(tester, status: 'Loading settings…', version: null, reduceMotion: true);

    // The card brings its own ground and never reads a theme: the design's
    // colours reach the canvas whatever the desktop is set to.
    expect(
      find.byType(SplashCardBody),
      paints
        ..line(color: _divider)
        ..circle(radius: 6)
        ..circle(radius: 3, color: _litDot),
    );
  });

  testWidgets('the failure page shows the headline and the error text', (tester) async {
    await tester.pumpWidget(const BootFailure(error: 'worker refused to start', mode: ThemeMode.system));

    expect(find.text('Zanshin could not start.'), findsOneWidget);
    expect(find.textContaining('worker refused to start'), findsOneWidget);
    // The page sits on the token theme and the window root: paper under the test platform's light brightness.
    final BuildContext page = tester.element(find.byType(Scaffold));
    expect(Theme.of(page).extension<ZsColors>(), ZsColors.paper);
    expect(ZsAppearance.maybeOf(page), isNotNull);
  });

  testWidgets('the failure page registers the app\'s and zanshin_ui\'s strings (Story 11.16)', (tester) async {
    await tester.pumpWidget(const BootFailure(error: 'x', mode: ThemeMode.system));

    final BuildContext page = tester.element(find.byType(Scaffold));
    expect(AppLocalizations.of(page), isNotNull);
    expect(ZsLocalizations.of(page), isNotNull);
  });
}

/// Where a line carrying [span] has to start so that its alphabetic baseline
/// lands on the footer baseline.
double _topForBaseline(InlineSpan span) {
  final TextPainter painter = _laidOut(span);
  final double top = _footerBaseline - painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  painter.dispose();
  return top;
}

/// How wide [span] comes out — the status box's width, and with it the dot.
double _widthOf(InlineSpan span) {
  final TextPainter painter = _laidOut(span);
  final double width = painter.width;
  painter.dispose();
  return width;
}

TextPainter _laidOut(InlineSpan span) => TextPainter(text: span, textDirection: TextDirection.ltr)..layout();

String _statusText(WidgetTester tester) =>
    (tester.widget<RichText>(find.byKey(splashStatusKey)).text as TextSpan).text ?? '';

/// Pumps a [SplashCard] on a surface the size of the card, so the assertions
/// can be written in the design's own coordinates.
Future<void> _pumpCard(
  WidgetTester tester, {
  required String status,
  required SplashVersion? version,
  bool reduceMotion = false,
}) {
  final statusNotifier = ValueNotifier<String>(status);
  addTearDown(statusNotifier.dispose);
  final versionNotifier = ValueNotifier<SplashVersion?>(version);
  addTearDown(versionNotifier.dispose);
  final reduceMotionNotifier = ValueNotifier<bool>(reduceMotion);
  addTearDown(reduceMotionNotifier.dispose);
  return _pumpCardWith(tester, status: statusNotifier, version: versionNotifier, reduceMotion: reduceMotionNotifier);
}

Future<void> _pumpCardWith(
  WidgetTester tester, {
  required ValueListenable<String> status,
  required ValueListenable<SplashVersion?> version,
  required ValueListenable<bool> reduceMotion,
}) async {
  tester.view
    ..physicalSize = splashWindowSize
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(SplashCard(status: status, version: version, reduceMotion: reduceMotion));
}
