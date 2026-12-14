// SPDX-License-Identifier: MIT

import 'dart:ui' show BoxHeightStyle;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show OrdinalSortKey, SemanticsProperties;
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/widgets.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../link_underline.dart';
import '../bookmarks/ref_links.dart';
import '../shell/shell_ref.dart';

/// A text whose bookmark and tag names ([ShellRefSpan]) are links while [links] leads them somewhere. Without such a
/// name it is a plain [Text].
///
/// It stays one [Text] with links too: a link is an underline in it and a control over the letters that show. A widget in
/// the text would change its line breaks, its ellipsis and what it reads as. A name that does not show is no link.
// WHY: Flutter needs a State for the ChangeNotifier that knows the links and their states.
// ignore: extra_lints/avoid_stateful_widget
class LinkedText extends StatefulWidget {
  /// [text] in [style].
  const LinkedText(
    this.text, {
    required this.style,
    required this.links,
    required this.identifier,
    this.onFollow,
    this.maxLines,
    this.softWrap = true,
    this.ring = ZsRingPlacement.outside,
    this.silent = false,
    this.semanticsLabel,
    super.key,
  });

  /// The text, made of [TextSpan]s only.
  final InlineSpan text;

  /// The style of [text].
  final TextStyle style;

  /// Where the names lead; null for no links.
  final RefLinks? links;

  /// What the links are found by: the first name's is [identifier]`-0`.
  final String identifier;

  /// Runs before a link goes where it leads.
  final VoidCallback? onFollow;

  /// How many lines show, the last one with an ellipsis; null for all.
  final int? maxLines;

  /// Whether the lines wrap; else they are cut at the right edge.
  final bool softWrap;

  /// Where a link's focus ring lies.
  final ZsRingPlacement ring;

  /// Whether VoiceOver gets only the links, because something else says the text.
  final bool silent;

  /// What VoiceOver says for the text; null for the text itself.
  final String? semanticsLabel;

  @override
  State<LinkedText> createState() => _LinkedTextState();
}

class _LinkedTextState extends State<LinkedText> {
  final _names = _Names();

  @override
  void initState() {
    super.initState();
    _names.follow(widget.links, _refsIn(widget.text));
  }

  @override
  void didUpdateWidget(LinkedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    _names.follow(widget.links, _refsIn(widget.text));
  }

  @override
  void dispose() {
    _names.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _names,
    builder: (context, _) => _names.anyOpen
        ? LayoutBuilder(
            builder: (context, box) => _Links(text: widget, names: _names, width: box.maxWidth),
          )
        : _Drawn(text: widget, span: widget.text),
  );
}

/// Whether [text] has a name that [links] leads somewhere now.
bool hasLinks(InlineSpan text, RefLinks? links) =>
    links != null && _refsIn(text).any((name) => links.pickOf(name.ref) != null);

/// A name in a text: its ref, its text and where its letters stand.
typedef _Name = ({ShellRef ref, String text, TextSelection letters});

/// The names in [text], in its order.
List<_Name> _refsIn(InlineSpan text) {
  final names = <_Name>[];
  var at = 0;
  text.visitChildren((span) {
    final int length = span is TextSpan ? span.text?.length ?? 0 : 0;
    if (span is ShellRefSpan) {
      names.add((
        ref: span.ref,
        text: span.text!,
        letters: TextSelection(baseOffset: at, extentOffset: at + length),
      ));
    }
    at += length;
    return true;
  });
  return names;
}

/// Which names of a text are links now, and which of those have the pointer or the keyboard focus.
class _Names extends ChangeNotifier {
  final _states = <WidgetStatesController>[];
  RefLinks? _links;
  var _names = const <_Name>[];
  var _open = const <bool>[];
  var _disposed = false;

  /// The names, in the order of the text.
  List<_Name> get names => _names;

  /// Whether one of them is a link.
  bool get anyOpen => _open.contains(true);

  /// Whether the name [i] is a link.
  bool isOpen(int i) => _open[i];

  /// The states of the link [i].
  WidgetStatesController states(int i) => _states[i];

  /// Whether the link [i] has the pointer or the keyboard focus.
  bool isLit(int i) {
    final Set<WidgetState> states = _states[i].value;
    return states.contains(WidgetState.hovered) || states.contains(WidgetState.focused);
  }

  /// Follows [links] for [names].
  void follow(RefLinks? links, List<_Name> names) {
    if (links != _links) {
      _links?.changes.removeListener(_linksChanged);
      _links = links?..changes.addListener(_linksChanged);
    }
    _names = names;
    while (_states.length < names.length) {
      _states.add(WidgetStatesController()..addListener(_tell));
    }
    _find();
  }

  /// Goes where the name [i] leads now, after [first].
  void go(int i, VoidCallback? first) {
    final VoidCallback? pick = _links?.pickOf(_names[i].ref);
    if (pick != null) {
      first?.call();
      pick();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _links?.changes.removeListener(_linksChanged);
    for (final WidgetStatesController states in _states) {
      states.dispose();
    }
    super.dispose();
  }

  void _linksChanged() {
    if (_find()) {
      _tell();
    }
  }

  /// Looks every name up; whether another set of them are links.
  bool _find() {
    final open = <bool>[for (final _Name name in _names) _links?.pickOf(name.ref) != null];
    if (listEquals(open, _open)) {
      return false;
    }
    for (var i = 0; i < open.length; i++) {
      // The control that set the states went while the pointer or the focus was on it.
      if (open[i] && !(_open.elementAtOrNull(i) ?? false) && _states[i].value.isNotEmpty) {
        _states[i].value = <WidgetState>{};
      }
    }
    _open = open;
    return true;
  }

  void _tell() {
    // A control drops its hover while it rebuilds for an inactive window, inside this text's own build: the text hears
    // it after that frame.
    final WidgetsBinding binding = WidgetsBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      binding.addPostFrameCallback((_) {
        if (!_disposed) {
          notifyListeners();
        }
      });
    } else {
      notifyListeners();
    }
  }
}

/// [text]'s [span] as a [Text].
class _Drawn extends StatelessWidget {
  const _Drawn({required this.text, required this.span});

  final LinkedText text;
  final InlineSpan span;

  @override
  Widget build(BuildContext context) {
    final drawn = Text.rich(
      span,
      style: text.style,
      semanticsLabel: text.semanticsLabel,
      maxLines: text.maxLines,
      softWrap: text.softWrap,
      overflow: text.maxLines == null ? null : TextOverflow.ellipsis,
    );
    return text.silent ? ExcludeSemantics(child: drawn) : drawn;
  }
}

/// [text], [width] wide, with the links among its [names].
class _Links extends StatelessWidget {
  const _Links({required this.text, required this.names, required this.width});

  final LinkedText text;
  final _Names names;
  final double width;

  @override
  Widget build(BuildContext context) {
    final List<List<Rect>> letters = _letters(context, text, names.names, width);
    return Stack(
      fit: StackFit.passthrough,
      // A link's focus ring reaches out of the text.
      clipBehavior: Clip.none,
      children: <Widget>[
        // The links lie inside the text, so without an order VoiceOver would say those left of its middle first.
        Semantics(
          sortKey: const OrdinalSortKey(0),
          child: _Drawn(text: text, span: _underlined(text.text, names, ZsColors.of(context))),
        ),
        for (final (int i, List<Rect> rects) in letters.indexed)
          if (names.isOpen(i) && rects.isNotEmpty)
            _Link(key: ValueKey<int>(i), text: text, names: names, at: i, letters: rects),
      ],
    );
  }
}

/// [span] with the links among its [names] underlined.
InlineSpan _underlined(InlineSpan span, _Names names, ZsColors colors) {
  var next = 0;
  InlineSpan draw(InlineSpan span) => switch (span) {
    ShellRefSpan(:final String? text, :final TextStyle? style) => switch (next++) {
      final int i when names.isOpen(i) => TextSpan(
        text: text,
        style: (style ?? const TextStyle()).merge(linkUnderline(colors, lit: names.isLit(i))),
      ),
      _ => span,
    },
    TextSpan(:final String? text, :final TextStyle? style, :final List<InlineSpan> children) => TextSpan(
      text: text,
      style: style,
      children: children.map(draw).toList(),
    ),
    _ => span,
  };
  return draw(span);
}

/// Where the letters of each of [names] show in [text], [width] wide, a box per line; empty for a name that does not
/// show.
List<List<Rect>> _letters(BuildContext context, LinkedText text, List<_Name> names, double width) {
  final painter = TextPainter(
    text: TextSpan(
      style: DefaultTextStyle.of(context).style.merge(text.style),
      children: <InlineSpan>[text.text],
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: text.maxLines,
    ellipsis: text.maxLines == null ? null : '…', // l10n-ignore: the one Text draws
  )..layout(maxWidth: text.softWrap ? width : double.infinity);
  final Rect shown = Offset.zero & Size(width, painter.height);
  final letters = <List<Rect>>[
    for (final (ref: _, text: _, :TextSelection letters) in names)
      <Rect>[
        for (final TextBox box in painter.getBoxesForSelection(letters, boxHeightStyle: BoxHeightStyle.max))
          if (box.toRect().intersect(shown) case final Rect rect when !rect.isEmpty) rect,
      ],
  ];
  painter.dispose();
  return letters;
}

/// The control over the [letters] of the name [at] in [text].
class _Link extends StatelessWidget {
  const _Link({required this.text, required this.names, required this.at, required this.letters, super.key});

  final LinkedText text;
  final _Names names;
  final int at;
  final List<Rect> letters;

  @override
  Widget build(BuildContext context) {
    final Rect shown = letters.reduce((a, b) => a.expandToInclude(b));
    // A ring inside would cover the first and the last letter: it gets its width of room beside them.
    final double room = text.ring == ZsRingPlacement.inside ? ZsMetrics.of(context).focusW : 0;
    final whole = Rect.fromLTRB(shown.left - room, shown.top, shown.right + room, shown.bottom);
    return Positioned.fromRect(
      rect: whole,
      // It cuts no paint, only where the pointer counts: beside a name that starts in the middle of a line and goes on in
      // the next lies other text.
      child: ClipPath(
        clipBehavior: Clip.none,
        clipper: _LettersClipper(<Rect>[for (final Rect rect in letters) rect.shift(-whole.topLeft)]),
        child: ZsControlCore(
          identifier: '${text.identifier}-$at',
          statesController: names.states(at),
          onActivate: () => names.go(at, text.onFollow),
          cursor: SystemMouseCursors.click,
          ring: text.ring,
          ringRadius: 3,
          semantics: SemanticsProperties(
            button: true,
            label: names.names[at].text,
            sortKey: OrdinalSortKey(at + 1),
          ),
          builder: (context, status) => const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _LettersClipper extends CustomClipper<Path> {
  const _LettersClipper(this.letters);

  final List<Rect> letters;

  @override
  Path getClip(Size size) => letters.fold(Path(), (path, rect) => path..addRect(rect));

  @override
  bool shouldReclip(_LettersClipper oldClipper) => !listEquals(letters, oldClipper.letters);
}
