// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:zanshin/src/features/bookmarks/list_model.dart' show ListModel;
import 'package:zanshin/src/features/bookmarks/ref_links.dart';
import 'package:zanshin/src/features/graph/graph_layout.dart';
import 'package:zanshin/src/features/graph/graph_search_controller.dart';
import 'package:zanshin/src/features/graph/graph_search_store.dart';
import 'package:zanshin/src/features/graph/graph_view_model.dart';
import 'package:zanshin/src/features/notifications/notifications_rail_item.dart';
import 'package:zanshin/src/features/shell/floating_shell.dart';
import 'package:zanshin/src/features/shell/shell_controller.dart';
import 'package:zanshin/src/features/shell/shell_ref.dart';
import 'package:zanshin/src/features/shell/shell_toasts.dart';
import 'package:zanshin/src/l10n/strings.dart';
import 'package:zanshin_core/zanshin_core.dart'
    show Bookmark, BookmarkKind, LocalBookmark, RemoteBookmark, ZanshinWarning, ZanshinWarningCode;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../catalogue_view_model.dart';
import '../graph/fake_graph_search_source.dart';
import '../graph/fake_graph_source.dart';
import 'graph.dart' show recordedLayout, requestedLayout;

/// The "Notifications" folder: the bell bottom left with each badge, its callout and its list, in a small window.
final notificationsFolder = WidgetbookFolder(
  name: 'Notifications',
  children: <WidgetbookNode>[
    WidgetbookComponent(
      name: 'Bell',
      useCases: <WidgetbookUseCase>[
        for (final _State state in _State.values)
          if (!state.list) state.useCase,
      ],
    ),
    WidgetbookComponent(
      name: 'List',
      useCases: <WidgetbookUseCase>[
        for (final _State state in _State.values)
          if (state.list) state.useCase,
      ],
    ),
  ],
);

/// What a demo shows: its messages, oldest first, and whether the list or the callout is open.
enum _State {
  noBadge('No badge', <_Sample>[_Sample.squashed]),
  warnBadge('Warning badge', <_Sample>[_Sample.squashed, _Sample.conflicts]),
  errorBadge('Error badge', <_Sample>[_Sample.conflicts, _Sample.squashed, _Sample.fetchFailed]),
  callout('Callout', <_Sample>[_Sample.conflicts, _Sample.squashed, _Sample.pushed, _Sample.fetchFailed]),
  pinned('Pinned', <_Sample>[_Sample.squashed]),
  filled(
    'Filled',
    <_Sample>[_Sample.pushed, _Sample.refused, _Sample.conflicts, _Sample.squashed, _Sample.fetchFailed],
    list: true,
  ),
  folded('Folded', <_Sample>[_Sample.conflicts], list: true),
  repeated('Repeated', <_Sample>[_Sample.patternBroken, _Sample.patternBroken, _Sample.patternBroken], list: true),
  names('With names', <_Sample>[_Sample.squashed, _Sample.fetchedNames], list: true),
  manyNames('Many names', <_Sample>[_Sample.manyNames], list: true),
  empty('Empty', <_Sample>[], list: true);

  const _State(this.label, this.samples, {this.list = false});

  final String label;
  final List<_Sample> samples;

  /// Whether the use case is about the list, not the bell.
  final bool list;

  WidgetbookUseCase get useCase => WidgetbookUseCase(
    name: label,
    builder: (context) => _NotificationsDemo(key: ValueKey<_State>(this), state: this),
  );
}

/// The sample messages.
enum _Sample {
  squashed,
  pushed,
  refused,
  conflicts,
  fetchFailed,

  /// A failed fetch whose message holds a diagram of jj's, wider than the list.
  patternBroken,

  /// A fetch that changed two bookmarks and a tag, with jj's warning: the list names them.
  fetchedNames,

  /// A fetch that changed 25 bookmarks: the list names 20.
  manyNames;

  static const _unreachable =
      "fatal: unable to access 'https://example.com/a/b.git/': Could not resolve host: example.com";
  static const _invalidPattern =
      'Invalid `remotes.origin.fetch-bookmarks`:  --> 1:32\n  |\n'
      '1 | glob:"feat/*" | glob:"fix/*" | bogus:"release/*"\n'
      '  |                                ^---------------^\n'
      '  |\n  = Invalid string pattern';
  static const _fetched = 'Fetched from origin · 2 bookmarks changed';
  static const _importFailed = <ZanshinWarning>[
    ZanshinWarning(code: ZanshinWarningCode.gitImportFailed, message: 'Failed to import some Git refs'),
  ];

  ShellToastEntry get entry => ShellToastEntry(
    tone: _tone,
    warned: this == _Sample.conflicts || this == _Sample.fetchedNames,
    kind: _tone == ZsToastTone.error ? ShellToastKind.syncFetchFailed : null,
    build: _toast,
    listText: _listText,
  );

  ZsToastTone get _tone => switch (this) {
    _Sample.squashed || _Sample.pushed || _Sample.manyNames => ZsToastTone.success,
    _Sample.refused || _Sample.conflicts || _Sample.fetchedNames => ZsToastTone.warn,
    _Sample.fetchFailed || _Sample.patternBroken => ZsToastTone.error,
  };

  ShellListTextBuilder? get _listText => switch (this) {
    _Sample.fetchedNames => (context) => (
      message: const TextSpan(text: _fetched),
      names: const <InlineSpan>[
        TextSpan(
          children: <InlineSpan>[
            TextSpan(text: 'bookmark: '),
            ShellRefSpan(
              ShellRef(RefKind.bookmark, 'feat/onboarding', remote: 'origin'),
              text: 'feat/onboarding@origin',
            ),
            TextSpan(text: ' [new] untracked'),
          ],
        ),
        TextSpan(
          children: <InlineSpan>[
            TextSpan(text: 'bookmark: '),
            ShellRefSpan(ShellRef(RefKind.bookmark, 'main', remote: 'origin'), text: 'main@origin'),
            TextSpan(text: ' [updated] tracked'),
          ],
        ),
        TextSpan(
          children: <InlineSpan>[
            TextSpan(text: 'tag: '),
            ShellRefSpan(ShellRef(RefKind.tag, 'v1.4.0', remote: 'origin'), text: 'v1.4.0@origin'),
            TextSpan(text: ' [new] untracked'),
          ],
        ),
      ],
      after: toastWithWarnings(ZsColors.of(context), null, _importFailed, warn: true),
    ),
    _Sample.manyNames => (context) => (
      message: const TextSpan(text: 'Fetched from origin · 25 bookmarks changed'),
      names: <InlineSpan>[
        for (var i = 0; i < 25; i++) TextSpan(text: 'bookmark: topic-${'$i'.padLeft(2, '0')}@origin [new] untracked'),
      ],
      after: null,
    ),
    _ => null,
  };

  // WHY: a ShellToastEntry builds a ZsToast, which the list reads as data.
  // ignore: extra_lints/avoid_returning_widgets
  ZsToast _toast(BuildContext context, VoidCallback dismiss) => ZsToast(
    tone: _tone,
    message: _message(ZsColors.of(context)),
    // As the app's toast of a failed fetch has it: the row then shows the text in mono.
    tooltip: switch (this) {
      _Sample.fetchFailed => _unreachable,
      _Sample.patternBroken => _invalidPattern,
      _ => null,
    },
    tooltipMono: true,
    actions: <ZsToastAction>[
      if (this == _Sample.squashed)
        ZsToastAction(
          label: 'Undo',
          tooltip: 'Takes back the last operation.',
          cmd: 'jj undo',
          identifier: 'undo',
          onPressed: dismiss,
        ),
      if (_tone == ZsToastTone.error)
        ZsToastAction(
          label: 'Retry',
          tooltip: 'Gets what is new from the remote.',
          cmd: 'jj git fetch',
          identifier: 'retry',
          onPressed: dismiss,
        ),
    ],
  );

  InlineSpan _message(ZsColors colors) => switch (this) {
    _Sample.squashed => TextSpan(
      children: <InlineSpan>[
        const TextSpan(text: 'Squashed '),
        toastMono(colors, 'ovknlmro'),
        const TextSpan(text: ' into '),
        toastMono(colors, 'vruxwmqv'),
      ],
    ),
    _Sample.pushed => TextSpan(
      children: <InlineSpan>[
        const TextSpan(text: 'Pushed '),
        toastMono(colors, 'feat/onboarding', ref: const ShellRef(RefKind.bookmark, 'feat/onboarding')),
        const TextSpan(text: ' to origin'),
      ],
    ),
    _Sample.refused => const TextSpan(text: 'Nothing undone — another operation came after it'),
    _Sample.conflicts => toastWithWarnings(
      colors,
      const TextSpan(text: 'Fetched from origin · 2 bookmarks changed'),
      const <ZanshinWarning>[
        ZanshinWarning(
          code: 'jj.unresolved_conflicts',
          message:
              'There are unresolved conflicts at these paths:\n'
              'README.md        2-sided conflict\n'
              'lib/main.dart    2-sided conflict',
        ),
      ],
    ),
    _Sample.fetchedNames => toastWithWarnings(colors, const TextSpan(text: _fetched), _importFailed),
    _Sample.manyNames => const TextSpan(text: 'Fetched from origin · 25 bookmarks changed'),
    _Sample.fetchFailed => const TextSpan(text: _unreachable),
    _Sample.patternBroken => const TextSpan(text: _invalidPattern),
  };
}

/// A project's messages for a catalogue shell, whose toasts are all gone and unseen.
class DemoNotifications {
  /// A success, a jj warning and a failure.
  DemoNotifications() : this._(_State.errorBadge.samples);

  DemoNotifications._(List<_Sample> samples) {
    for (final (int i, _Sample sample) in samples.indexed) {
      _at = _opened.subtract(Duration(minutes: (samples.length - 1 - i) * 7));
      final ShellToastEntry entry = sample.entry;
      toasts
        ..show(entry)
        ..hide(entry);
    }
  }

  /// The messages.
  late final toasts = ShellToasts(now: () => _at);

  final _opened = DateTime.now();
  late final _now = ValueNotifier<int>(_opened.millisecondsSinceEpoch);
  final _refs = _DemoRefs();
  late DateTime _at;

  /// The bell over [toasts].
  ShellRailItem item(BuildContext context) =>
      NotificationsRailItem(context.l10n, toasts, now: _now, links: _refs.links);

  /// Disposes the messages.
  void dispose() {
    toasts.dispose();
    _now.dispose();
    _refs.dispose();
  }
}

/// The lists that hold the bookmarks and the tag the samples name, so their names are links.
class _DemoRefs {
  _DemoRefs() {
    _graph.init(FakeGraphSource((request) => requestedLayout('design-all', request)), revset: _search.revset);
  }

  static const _origin = RemoteBookmark('origin', tracked: true);

  static Bookmark _ref(String name, BookmarkKind kind) =>
      Bookmark(name: name, target: _layout().keyOf(0), kind: kind, conflicted: false, synced: true);

  static GraphLayout _layout() => recordedLayout('design-all', const GraphViewOptions(), inlineContent: false);

  final _graph = GraphViewModel();
  late final _search = GraphSearchController(
    model: _graph,
    source: _DemoRefSource(const <Bookmark>[]),
    store: MemoryGraphSearchStore(),
  );
  late final _bookmarks = ListModel.bookmark(
    _DemoRefSource(<Bookmark>[
      _ref('feat/onboarding', const LocalBookmark()),
      _ref('feat/onboarding', _origin),
      _ref('main', _origin),
    ]),
    search: _search,
  );
  late final _tags = ListModel.tag(_DemoRefSource(<Bookmark>[_ref('v1.4.0', _origin)]), search: _search);

  /// Where the samples' names lead.
  late final links = RefLinks(bookmarks: _bookmarks, tags: _tags);

  void dispose() {
    _bookmarks.dispose();
    _tags.dispose();
    _search.dispose();
    _graph.dispose();
  }
}

/// A list source that holds [refs].
class _DemoRefSource extends FakeGraphSearchSource {
  _DemoRefSource(this.refs) : super(_DemoRefs._layout, latency: Duration.zero);

  final List<Bookmark> refs;

  @override
  Future<List<Bookmark>> bookmarks() async => refs;
}

/// The bell of [state]'s messages in a window of its own.
class _NotificationsDemo extends StatelessWidget {
  const _NotificationsDemo({required this.state, super.key});

  final _State state;

  @override
  Widget build(BuildContext context) => FittedBox(
    child: SizedBox(
      width: 880,
      height: 560,
      child: catalogueViewModelFactory(() => _NotificationsDemoModel(state))(
        builder: (context, model, _) => ListenableBuilder(
          listenable: model.notifications.toasts,
          builder: (context, _) => FloatingShell(
            controller: model.shell,
            cornerItem: model.notifications.item(context),
            canvas: const ZsCanvas(),
          ),
        ),
      ),
    ),
  );
}

/// [_NotificationsDemo]'s messages and the shell controller, opened in its state.
class _NotificationsDemoModel extends ChangeNotifier {
  _NotificationsDemoModel(_State state) : notifications = DemoNotifications._(state.samples) {
    if (state == _State.callout) {
      shell.railEnter('notifications');
    } else if (state.list || state == _State.pinned) {
      shell.activate('notifications');
    }
  }

  final DemoNotifications notifications;
  final shell = ShellController();

  @override
  void dispose() {
    shell.dispose();
    notifications.dispose();
    super.dispose();
  }
}
