// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderAbstractViewport, RenderProxyBox;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:material_ui/material_ui.dart' show Material, MaterialType, TextField;
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import '../projects/project_session.dart' show ProjectSession;
import '../shell/shell_toasts.dart' show toastSlot;
import '../window/app_window_actions.dart' show ProjectConfigFile;
import '../window/installed_code_fonts.dart' show CodeStyleScope;
import 'settings_page.dart';
import 'settings_view_model.dart';

part 'settings_config_file_page.factory.dart';

/// The Config file page (DS components/settings/ConfigFilePage.{jsx,prompt.md}, settings.css `.zs-cfg*`): the GUI half
/// of `jj config edit --<scope>` inside a Settings tab — General's user file, Project's repo file, or the file of a
/// project that need not be open ([projectFile]).
///
/// - **The well** (`--code-bg`, `--radius-well`, 1 px `--fl-border`; `--accent-ring` while the editor has focus,
///   `--rem` with an error): a 30 px bar naming the file and its state (*Edited* with a gold dot · *✓ Saved* for 1.6 s
///   after a save), the changed-on-disk notice, then a gutter of line numbers (at least 44 px) beside the editor — the
///   file's exact text in the Settings code style ([CodeStyleScope]), no wrapping, scrolling both ways.
///   Tab moves focus; no tab characters.
/// - **Height** — the editor takes what the window leaves, and at least six lines. Where that does not fit, the heading,
///   the well and jj's message scroll together, above Revert and Save, which stay. A refused Save scrolls to jj's
///   message, Show to the marked spot, typing to the caret; at the end of the editor's text the scroll moves the page.
/// - **Save** (gold, ⌘S; ↩ wherever the focus is outside the editor, nothing while Save is off) writes the draft
///   through jj, which checks it first; a refusal writes nothing and shows jj's message under the well — with its spot
///   marked (gutter number in `--rem`, the span wavy-underlined), its line and column, a sentence and **Show** when jj
///   names the spot. It stays until the next Save or Revert.
///   **Revert** goes back to the saved text. Both are off while nothing changed. A landed save re-reads Settings
///   ([SettingsViewModel.configFileSaved]) and tells the session, which opens the project the file kept from opening
///   ([ProjectSession.configFileSaved]).
/// - **Changed on disk** (a watch on the file): without edits the page shows the new text; with edits a notice offers
///   **Reload**, which replaces the draft. Save still writes the draft.
/// - [onEditing] reports whether the draft differs from the saved text, so the window asks before it is left.
///
/// Identifiers: `settings-config-editor`, `-error`, `-stale`, `-save`, `-revert`, `-reload`, `-show`.
// WHY: Flutter needs a State for the editor's text, undo and scroll controllers and its FocusNode.
// ignore: extra_lints/avoid_stateful_widget
class SettingsConfigFilePage extends StatefulWidget {
  /// The page editing [scope]'s file through [vm]'s environment.
  @assistedInject
  const SettingsConfigFilePage({
    @assisted required this.vm,
    @assisted required this.scope,
    @assisted required this.back,
    @assisted required this.onBack,
    @assisted required this.onEditing,
    @assisted this.projectFile,
    @assisted super.key,
  });

  /// The Settings view model: the environment, the project, the re-read after a save.
  final SettingsViewModel vm;

  /// The file's scope: user, or repo for a project's file.
  final ConfigScope scope;

  /// The tab's name, where back leads.
  final String back;

  /// Back to the tab (⌘[ too); the window asks first while there are edits.
  final VoidCallback onBack;

  /// Whether the draft has edits, on every change of it.
  final ValueChanged<bool> onEditing;

  /// The project whose repo file the page edits; null for the open project's and for the user's file.
  final ProjectConfigFile? projectFile;

  @override
  State<SettingsConfigFilePage> createState() => _SettingsConfigFilePageState();
}

/// jj's refusal of a config file's text (`jj.config_parse_error`, Story 11.19): its [message] verbatim and, when jj
/// knows the spot, the draft's UTF-16 [range] with its 1-based [line] and [column] (characters before it on its line
/// plus one).
@immutable
final class ConfigParseFailure {
  /// A refusal reading [message], at [range] when known.
  const ConfigParseFailure({required this.message, this.range, this.line, this.column});

  static final _span = RegExp(r'^(\d+)\.\.(\d+)\n');

  /// The failure [error] means for [draft], or null when [error] is no parse error. The bridge's context is
  /// `"<start>..<end>\n<message>"` (a UTF-8 byte span) or just the message (docs/rust-error-codes.md); jj's message
  /// itself is never read.
  static ConfigParseFailure? of(ZanshinFfiException error, String draft) {
    if (error.code != 'jj.config_parse_error') {
      return null;
    }
    final String context = error.context ?? error.code;
    final RegExpMatch? span = _span.firstMatch(context);
    if (span == null) {
      return ConfigParseFailure(message: context);
    }
    final int start = _utf16At(draft, int.parse(span[1]!));
    final int end = math.max(start, _utf16At(draft, int.parse(span[2]!)));
    final String before = draft.substring(0, start); // change-id-ignore: a config file's text
    final int lineStart = before.lastIndexOf('\n') + 1;
    return ConfigParseFailure(
      message: context.substring(span.end),
      range: TextRange(start: start, end: end),
      line: '\n'.allMatches(before).length + 1,
      column: before.substring(lineStart).runes.length + 1,
    );
  }

  /// The UTF-16 offset of the UTF-8 byte offset [byte] in [text], clamped to its end.
  static int _utf16At(String text, int byte) {
    var bytes = 0;
    var offset = 0;
    for (final int rune in text.runes) {
      if (bytes >= byte) {
        break;
      }
      bytes += rune < 0x80
          ? 1
          : rune < 0x800
          ? 2
          : rune < 0x10000
          ? 3
          : 4;
      offset += rune > 0xFFFF ? 2 : 1;
    }
    return offset;
  }

  /// jj's message, verbatim (it may span lines).
  final String message;

  /// The spot in the draft, or null when jj names none.
  final TextRange? range;

  /// The spot's line, or null.
  final int? line;

  /// The spot's column, or null.
  final int? column;
}

/// The editor's text: [mark] — jj's parse span — wavy-underlined in `--rem` over `--rem-bg` (DS settings.css:114).
class _ConfigEditingController extends ZsTextEditingController {
  TextRange? mark;

  @override
  TextSpan buildTextSpan({required BuildContext context, required bool withComposing, TextStyle? style}) {
    final TextRange? mark = this.mark;
    final bool composing = withComposing && value.isComposingRangeValid && !value.composing.isCollapsed;
    if (composing || mark == null || !mark.isValid || mark.isCollapsed || mark.end > text.length) {
      return super.buildTextSpan(context: context, withComposing: withComposing, style: style);
    }
    final ZsColors colors = ZsColors.of(context);
    return TextSpan(
      style: style,
      children: <InlineSpan>[
        TextSpan(text: mark.textBefore(text)),
        TextSpan(
          text: mark.textInside(text),
          style: TextStyle(
            backgroundColor: colors.remBg,
            decoration: TextDecoration.underline,
            decorationStyle: TextDecorationStyle.wavy,
            decorationColor: colors.rem,
          ),
        ),
        TextSpan(text: mark.textAfter(text)),
      ],
    );
  }
}

class _SettingsConfigFilePageState extends State<SettingsConfigFilePage> {
  late final _page = _ConfigFilePageController(
    vm: widget.vm,
    scope: widget.scope,
    projectRoot: widget.projectFile?.root,
  );

  @override
  void initState() {
    super.initState();
    _page
      ..editing.addListener(() => widget.onEditing(_page.editing.value))
      ..attach();
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _page,
    builder: (context, _) {
      final AppLocalizations s = context.l10n;
      final String? project = widget.projectFile?.name ?? widget.vm.projectName;
      return CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyS, meta: true): () => unawaited(_page.save()),
          // SettingsPage binds it for what is inside it; Show, Revert and Save are not.
          const SingleActivator(LogicalKeyboardKey.bracketLeft, meta: true): widget.onBack,
        },
        child: ZsDefaultButtonScope(
          onDefault: _page.dirty ? () => unawaited(_page.save()) : null,
          child: _PageLayout(
            page: _page,
            heading: SettingsPage(
              back: widget.back,
              onBack: widget.onBack,
              title: s.settingsConfigTitle,
              intro: widget.scope == ConfigScope.user
                  ? TextSpan(text: s.settingsConfigIntroUser)
                  : settingsNameSpan(context, s.settingsConfigIntroProject(toastSlot(0)), project ?? widget.back),
              spacing: 14,
              children: <Widget>[Expanded(child: _Well(page: _page))],
            ),
          ),
        ),
      );
    },
  );
}

/// The page laid out in the window: [heading] with the well, and jj's message, scrolling together once they do not
/// fit, and below them Revert and Save. While they fit, the well fills what the others leave.
class _PageLayout extends StatelessWidget {
  const _PageLayout({required this.page, required this.heading});

  final _ConfigFilePageController page;

  /// The page's heading over its well.
  final Widget heading;

  @override
  Widget build(BuildContext context) => FocusTraversalGroup(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: ZsScrollArea(
            controller: page.scroll,
            child: CustomScrollView(
              controller: page.scroll,
              slivers: <Widget>[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                  sliver: SliverFillRemaining(
                    hasScrollBody: false,
                    // A group of its own: scrolled, Show can lie lower than Revert, and still comes before it.
                    child: FocusTraversalGroup(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 14,
                        children: <Widget>[
                          Expanded(child: _HeadingHeight(child: heading)),
                          if (page.parse != null || page.failure != null) _SaveError(key: page.errorKey, page: page),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 18),
          child: _Footer(page: page),
        ),
      ],
    ),
  );
}

/// Answers for the height a [SettingsPage] needs as if it were no wider than its intro gets. The intro is 500 wide at
/// the most, but a [ConstrainedBox] asked for its height passes on the width it is asked with: in a wide window the
/// answer would miss the intro's last line, and the editor would be lower by it.
class _HeadingHeight extends SingleChildRenderObjectWidget {
  const _HeadingHeight({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHeadingHeight();
}

class _RenderHeadingHeight extends RenderProxyBox {
  /// The intro's greatest width and the padding beside it.
  static const double _introWidth = 500 + 2 * 4;

  @override
  double computeMaxIntrinsicHeight(double width) => super.computeMaxIntrinsicHeight(math.min(width, _introWidth));
}

/// What the page owns beside its widget: the editor's text, focus, undo history and scroll positions, the saved text,
/// the last Save's refusal, the *✓ Saved* mark and the watch on the file. It notifies where the page used to rebuild.
class _ConfigFilePageController extends ChangeNotifier {
  /// The page editing [scope]'s file through [vm]'s environment, for the project at [projectRoot] when given.
  _ConfigFilePageController({required this.vm, required this.scope, required this.projectRoot});

  /// The Settings view model: the environment, the project, the re-read after a save.
  final SettingsViewModel vm;

  /// The file's scope: user, or repo for a project's file.
  final ConfigScope scope;

  /// The project whose file it is, or null for the open one.
  final String? projectRoot;

  /// Whether the draft differs from the saved text; the page reports each change, and a dispose with edits reports
  /// false.
  final editing = ValueNotifier<bool>(false);

  /// The editor's text.
  final text = _ConfigEditingController();

  /// The editor's focus.
  final focus = FocusNode(debugLabel: 'config file editor');

  /// The editor's undo history.
  final undo = UndoHistoryController();

  /// The page's scroll position.
  final scroll = ScrollController();

  /// jj's message under the well, for its place in the page.
  final GlobalKey errorKey = GlobalKey(debugLabel: 'config file error');

  /// The editor's vertical scroll position.
  final vertical = ScrollController();

  /// The editor's horizontal scroll position.
  final horizontal = ScrollController();

  /// Whether the file is still being read.
  var loading = true;

  /// Why the file could not be read, or null.
  String? loadError;

  /// The file's path, once read.
  String? path;

  /// jj's parse refusal of the last Save, or null.
  ConfigParseFailure? parse;

  /// Another failure of the last Save, or null.
  String? failure;

  /// Whether *✓ Saved* shows.
  var justSaved = false;

  /// The file's text on disk while it differs from the saved text under edits (the notice shows), else null.
  String? disk;

  var _saved = '';
  var _saving = false;

  /// The draft the last refused Save sent; the spot is marked only while the text still is that draft.
  String? _errorDraft;

  Timer? _justSavedTimer;
  StreamSubscription<void>? _watch;

  // A read, a save or the timer may still finish after the controller is disposed.
  var _disposed = false;

  /// jj's spot in the text, while the text is still the refused draft, else null.
  TextRange? get markedRange => text.text == _errorDraft ? parse?.range : null;

  /// Whether the draft differs from the saved text.
  bool get dirty => !loading && loadError == null && text.text != _saved;

  String? get _root => projectRoot ?? vm.root;

  /// Starts following the text and the focus, and reads the file.
  void attach() {
    text.addListener(_changed);
    focus.addListener(_refocused);
    unawaited(_load());
  }

  /// Reload: the file on disk replaces the draft.
  void reload() {
    _saved = disk ?? _saved;
    disk = null;
    _clearError();
    text.text = _saved;
    _changed();
  }

  /// Revert: back to the saved text.
  void revert() {
    _clearError();
    text.text = _saved;
    _changed();
  }

  /// Save: writes the draft through jj, or shows its refusal.
  Future<void> save() async {
    final String? path = this.path;
    if (!dirty || _saving || path == null) {
      return;
    }
    final String draft = text.text;
    _saving = true;
    try {
      await vm.environment.configFileWrite(path, draft, workspaceRoot: _root);
    } on ZanshinFfiException catch (error) {
      if (_disposed) {
        return;
      }
      final ConfigParseFailure? refusal = ConfigParseFailure.of(error, draft);
      parse = refusal;
      _errorDraft = draft;
      failure = refusal == null ? settingsErrorText(error) : null;
      justSaved = false;
      notifyListeners();
      show();
      unawaited(_showError());
      return;
    } finally {
      _saving = false;
    }
    // Before the check: a window closed right after Save still opens the project.
    unawaited(vm.session.configFileSaved(path));
    if (_disposed) {
      return;
    }
    _saved = draft;
    disk = null;
    _clearError();
    justSaved = true;
    _justSavedTimer?.cancel();
    _justSavedTimer = Timer(const Duration(milliseconds: 1600), _savedShown);
    _changed();
    await vm.configFileSaved();
  }

  /// Show: the caret goes to the marked spot.
  void show() {
    final TextRange? range = markedRange;
    if (range == null) {
      return;
    }
    focus.requestFocus();
    final int offset = math.min(range.start, text.text.length);
    text.selection = TextSelection.collapsed(offset: offset);
    // A selection set in code does not scroll the editor; once the frame has laid it out, the caret is brought into
    // the well's view (its scroll views are the editor's ancestors).
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!_disposed) {
          focus.context?.findAncestorStateOfType<EditableTextState>()?.bringIntoView(TextPosition(offset: offset));
        }
      })
      ..ensureVisualUpdate();
  }

  /// What the editor could not scroll at the end of its text moves the page, and a flick rolls on there.
  bool editorOverscrolled(OverscrollNotification notification) {
    if (notification.metrics.axis == Axis.vertical) {
      scroll.position.pointerScroll(notification.overscroll);
      if (notification.velocity != 0) {
        (scroll.position as ScrollPositionWithSingleContext).goBallistic(notification.velocity);
      }
    }
    return false;
  }

  @override
  void dispose() {
    // A page dropped with edits (a project switch re-keys it) leaves no edits behind.
    editing
      ..value = false
      ..dispose();
    unawaited(_watch?.cancel());
    _justSavedTimer?.cancel();
    text.dispose();
    focus.dispose();
    undo.dispose();
    scroll.dispose();
    vertical.dispose();
    horizontal.dispose();
    _disposed = true;
    super.dispose();
  }

  void _refocused() => notifyListeners();

  void _changed() {
    editing.value = dirty;
    notifyListeners();
  }

  /// Scrolls the page to jj's message: its top to the top of the page's room, or the page to its end if that comes
  /// first.
  Future<void> _showError() async {
    // The frame lays the message out, and after it the editor starts to scroll to its caret, animated. The message goes
    // first, and a jump ends that animation.
    await WidgetsBinding.instance.endOfFrame;
    final RenderObject? message = errorKey.currentContext?.findRenderObject();
    if (_disposed || message == null) {
      return;
    }
    final double top = RenderAbstractViewport.of(message).getOffsetToReveal(message, 0).offset;
    scroll.jumpTo(math.min(top, scroll.position.maxScrollExtent));
  }

  void _savedShown() {
    if (!_disposed) {
      justSaved = false;
      notifyListeners();
    }
  }

  Future<ConfigFileText> _read() => vm.environment.configFileRead(scope, workspaceRoot: _root);

  Future<void> _load() async {
    try {
      final ConfigFileText file = await _read();
      if (_disposed) {
        return;
      }
      path = file.path;
      _saved = file.text;
      loading = false;
      text.text = file.text;
      // An empty file leaves the text as it was: no notification rebuilds the page.
      _changed();
      _watch = vm.environment.fileChanges(file.path).listen((_) => unawaited(_diskChanged()), onError: (Object _) {});
    } on ZanshinFfiException catch (error) {
      if (!_disposed) {
        loading = false;
        loadError = settingsErrorText(error);
        notifyListeners();
      }
    }
  }

  /// The file changed on disk: read again; new text replaces a clean draft, or raises the notice over edits.
  Future<void> _diskChanged() async {
    // Zanshin's own save reports here too; its text is the saved one once the save returns.
    if (_saving) {
      return;
    }
    final ConfigFileText file;
    try {
      file = await _read();
    } on ZanshinFfiException {
      return;
    }
    if (_disposed) {
      return;
    }
    if (file.text == _saved) {
      // The file is back to the saved text: an earlier change's notice no longer holds.
      if (disk != null) {
        disk = null;
        notifyListeners();
      }
      return;
    }
    if (dirty && file.text != text.text) {
      disk = file.text;
      notifyListeners();
      return;
    }
    _saved = file.text;
    disk = null;
    if (text.text == file.text) {
      _changed();
    } else {
      text.text = file.text;
    }
  }

  void _clearError() {
    parse = null;
    failure = null;
    _errorDraft = null;
  }
}

/// The well: the bar, the changed-on-disk notice and the editor, or the read's error.
class _Well extends StatelessWidget {
  const _Well({required this.page});

  final _ConfigFilePageController page;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final String? loadError = page.loadError;
    if (loadError != null) {
      return Align(
        alignment: AlignmentDirectional.topStart,
        child: Text(
          loadError,
          style: ZsType.body.copyWith(fontSize: ZsType.fsMd, color: colors.rem),
        ),
      );
    }
    final bool error = page.parse != null || page.failure != null;
    final radius = BorderRadius.circular(metrics.radiusWell);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.codeBg,
        borderRadius: radius,
        border: Border.all(
          color: error
              ? colors.rem
              : page.focus.hasFocus
              ? colors.accentRing
              : colors.flBorder,
        ),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _Bar(page: page),
            if (page.disk != null) _Notice(page: page),
            if (!page.loading) Expanded(child: _Editor(page: page)),
          ],
        ),
      ),
    );
  }
}

/// The well's bar: the file's path and its state (*Edited* · *✓ Saved*).
class _Bar extends StatelessWidget {
  const _Bar({required this.page});

  final _ConfigFilePageController page;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final TextStyle state = ZsType.body.copyWith(fontSize: ZsType.fsSm, color: colors.textDim);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.flBorder)),
      ),
      child: SizedBox(
        height: 30,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            spacing: 12,
            children: <Widget>[
              Expanded(
                child: Text(
                  page.path ?? '',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: ZsType.id.copyWith(fontSize: ZsType.fsSm, color: colors.textDim),
                ),
              ),
              if (page.dirty)
                _BarState(
                  mark: DecoratedBox(
                    decoration: BoxDecoration(color: colors.gold, shape: BoxShape.circle),
                    child: const SizedBox.square(dimension: 6),
                  ),
                  label: s.settingsConfigEdited,
                  style: state,
                )
              else if (page.justSaved)
                _BarState(
                  mark: ZanshinIcon(ZI.check, size: ZsIconSize.xs, color: colors.textDim),
                  label: s.settingsConfigSaved,
                  style: state,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The file's state in the bar: its [mark], then its [label].
class _BarState extends StatelessWidget {
  const _BarState({required this.mark, required this.label, required this.style});

  /// The state's dot or icon.
  final Widget mark;

  /// The state's text.
  final String label;

  /// The style of [label].
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 4,
    children: <Widget>[
      mark,
      Text(label, style: style),
    ],
  );
}

/// The changed-on-disk notice with Reload.
class _Notice extends StatelessWidget {
  const _Notice({required this.page});

  final _ConfigFilePageController page;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return Semantics(
      identifier: 'settings-config-stale',
      container: true,
      liveRegion: true,
      child: ColoredBox(
        color: colors.warnBg,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
          child: Row(
            spacing: 8,
            children: <Widget>[
              ZanshinIcon(ZI.conflict, size: ZsIconSize.sm, color: colors.warn),
              Expanded(
                child: Text(
                  s.settingsConfigStale,
                  style: ZsType.body.copyWith(fontSize: ZsType.fsMd, color: colors.text),
                ),
              ),
              ZsButton(label: s.settingsConfigReload, onPressed: page.reload, identifier: 'settings-config-reload'),
            ],
          ),
        ),
      ),
    );
  }
}

/// The editor with its gutter of line numbers, both scrolling; it asks for [_leastLines] lines and takes what it gets.
class _Editor extends StatelessWidget {
  const _Editor({required this.page});

  /// The lines the editor shows at the least (DS ConfigFilePage.prompt.md).
  static const _leastLines = 6;

  final _ConfigFilePageController page;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final TextStyle code = CodeStyleScope.of(context);
    final TextStyle style = code.copyWith(color: colors.text);
    final strut = StrutStyle.fromTextStyle(code, forceStrutHeight: true);
    final _ConfigEditingController controller = page.text;
    final String text = controller.text;
    final TextRange? marked = page.markedRange;
    final int? errorLine = marked == null ? null : page.parse?.line;
    // Read by buildTextSpan in this frame's EditableText build, which follows this one.
    controller.mark = marked;
    final TextStyle gutter = style.copyWith(color: colors.textFaint);
    final line = TextPainter(
      text: TextSpan(style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      strutStyle: strut,
    );
    final double least = _leastLines * line.preferredLineHeight + 2 * _EditorField._verticalPadding;
    line.dispose();
    // The box's own height only answers how high the page has to be; the well lays it out to the room it has.
    return SizedBox(
      height: least,
      child: LayoutBuilder(
        builder: (context, box) => _EditorLayout(
          page: page,
          box: box,
          text: text,
          errorLine: errorLine,
          style: style,
          gutter: gutter,
          strut: strut,
        ),
      ),
    );
  }
}

/// The editor laid out in its [box]: the gutter beside the editor, as wide as its longest line, both scrolling.
class _EditorLayout extends StatelessWidget {
  const _EditorLayout({
    required this.page,
    required this.box,
    required this.text,
    required this.errorLine,
    required this.style,
    required this.gutter,
    required this.strut,
  });

  /// The gutter's least width (DS settings.css:108); a large code size widens it to fit the numbers.
  static const double _minGutter = 44;

  final _ConfigFilePageController page;

  /// The room the editor gets.
  final BoxConstraints box;

  /// The draft's text.
  final String text;

  /// The gutter number jj's refusal marks, or null.
  final int? errorLine;

  /// The editor's text style.
  final TextStyle style;

  /// The gutter's text style.
  final TextStyle gutter;

  /// The line height the gutter and the editor share.
  final StrutStyle strut;

  @override
  Widget build(BuildContext context) {
    final int lines = '\n'.allMatches(text).length + 1;
    // No wrapping: the editor is as wide as its longest line (the padding and the caret beside it).
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      strutStyle: strut,
    )..layout();
    final double textWidth = painter.width;
    painter.dispose();
    final numbers = TextPainter(
      text: TextSpan(text: '0' * '$lines'.length, style: gutter),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    // The numbers' 10 px right padding and as much room on their left, so wide numbers keep off the well's edge.
    final double gutterWidth = math.max(_minGutter, numbers.width.ceilToDouble() + 20);
    numbers.dispose();
    final double width = math.max(box.maxWidth - gutterWidth, textWidth + 24 + 4);
    return Stack(
      children: <Widget>[
        ZsScrollArea(
          controller: page.vertical,
          horizontalController: page.horizontal,
          child: NotificationListener<OverscrollNotification>(
            onNotification: page.editorOverscrolled,
            child: SingleChildScrollView(
              controller: page.vertical,
              physics: _EditorPhysics(page: page.scroll),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _Gutter(width: gutterWidth, lines: lines, errorLine: errorLine, style: gutter, strut: strut),
                  Expanded(
                    child: _EditorField(page: page, width: width, minHeight: box.maxHeight, style: style, strut: strut),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: gutterWidth,
          top: 0,
          bottom: 0,
          width: 1,
          child: ColoredBox(color: ZsColors.of(context).flBorder),
        ),
      ],
    );
  }
}

/// The editor's vertical scroll physics: while [page] can go on in the direction of a scroll, the editor stops at the
/// end of its text and reports the rest, which [_ConfigFilePageController.editorOverscrolled] gives to the page. Else
/// the platform's physics, which bounces on the Mac. Only the trackpad needs it: the wheel goes on to the page by itself.
class _EditorPhysics extends ScrollPhysics {
  const _EditorPhysics({required this.page, super.parent});

  /// The page's scroll position.
  final ScrollController page;

  @override
  _EditorPhysics applyTo(ScrollPhysics? ancestor) => _EditorPhysics(page: page, parent: buildParent(ancestor));

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) => _pageGoesOn(value - position.pixels)
      ? const ClampingScrollPhysics().applyBoundaryConditions(position, value)
      : super.applyBoundaryConditions(position, value);

  /// A flick that the page takes over rolls as if the text had no end: the bounce there would slow it down before the
  /// page gets its speed.
  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) => super.createBallisticSimulation(
    _pageGoesOn(velocity) && !position.outOfRange
        ? position.copyWith(minScrollExtent: double.negativeInfinity, maxScrollExtent: double.infinity)
        : position,
    velocity,
  );

  /// Whether the page can scroll on in the direction of [delta].
  bool _pageGoesOn(double delta) {
    if (delta == 0 || !page.hasClients) {
      return false;
    }
    final ScrollPosition position = page.position;
    return (delta > 0 ? position.extentAfter : position.extentBefore) > 0;
  }
}

/// The gutter: the line numbers, right-aligned, [errorLine] in `--rem`.
class _Gutter extends StatelessWidget {
  const _Gutter({
    required this.width,
    required this.lines,
    required this.errorLine,
    required this.style,
    required this.strut,
  });

  /// The gutter's width.
  final double width;

  /// How many lines the draft has.
  final int lines;

  /// The number jj's refusal marks, or null.
  final int? errorLine;

  /// The numbers' text style.
  final TextStyle style;

  /// The line height the gutter shares with the editor.
  final StrutStyle strut;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return SizedBox(
      width: width,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, _EditorField._verticalPadding, 10, _EditorField._verticalPadding),
          child: Text.rich(
            TextSpan(
              children: <InlineSpan>[
                for (var line = 1; line <= lines; line++)
                  TextSpan(
                    text: line == lines ? '$line' : '$line\n',
                    style: line == errorLine
                        ? TextStyle(
                            color: colors.rem,
                            fontWeight: FontWeight.w600,
                            fontVariations: const <FontVariation>[FontVariation.weight(600)],
                          )
                        : null,
                  ),
              ],
            ),
            textAlign: TextAlign.right,
            style: style,
            strutStyle: strut,
          ),
        ),
      ),
    );
  }
}

/// The editor itself, [width] wide and at least [minHeight] high, scrolling sideways.
class _EditorField extends StatelessWidget {
  const _EditorField({
    required this.page,
    required this.width,
    required this.minHeight,
    required this.style,
    required this.strut,
  });

  /// The room above and below the text, and above and below the gutter's numbers beside it.
  static const double _verticalPadding = 8;

  final _ConfigFilePageController page;

  /// The editor's width.
  final double width;

  /// The editor's least height.
  final double minHeight;

  /// The editor's text style.
  final TextStyle style;

  /// The line height the editor shares with the gutter.
  final StrutStyle strut;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    // A scroll view that is past its end jumps back when its content is laid out. At the normal text size Flutter's
    // text field takes the system's text scaler for a new one and asks for a layout at every rebuild; the mouse pointer
    // leaving the text is enough. It recognizes a linear scaler of the same size.
    // Upstream: https://github.com/flutter/flutter/issues/198906
    final scaler = TextScaler.linear(MediaQuery.textScalerOf(context).scale(1));
    return SingleChildScrollView(
      controller: page.horizontal,
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: width,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: _verticalPadding),
            child: Semantics(
              identifier: 'settings-config-editor',
              label: s.settingsConfigEditorLabel(page.path ?? ''),
              child: Material(
                type: MaterialType.transparency,
                child: Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  includeSemantics: false,
                  onKeyEvent: (_, event) => zsTextMenuKey(event) ?? KeyEventResult.ignored,
                  child: MediaQuery(
                    data: MediaQuery.of(context).copyWith(textScaler: scaler),
                    child: TextField(
                      controller: page.text,
                      focusNode: page.focus,
                      decoration: null,
                      style: style,
                      strutStyle: strut,
                      maxLines: null,
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.newline,
                      autocorrect: false,
                      enableSuggestions: false,
                      smartDashesType: SmartDashesType.disabled,
                      smartQuotesType: SmartQuotesType.disabled,
                      cursorColor: ZsColors.of(context).text,
                      undoController: page.undo,
                      // The DS text menu (TextField.prompt.md:11).
                      contextMenuBuilder: (context, state) => zsTextContextMenu(context, state, page.undo),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The last Save's refusal under the well: jj's message, and its spot with Show when jj names one.
class _SaveError extends StatelessWidget {
  const _SaveError({required this.page, super.key});

  final _ConfigFilePageController page;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final ConfigParseFailure? parse = page.parse;
    final int? line = parse?.line;
    final int? column = parse?.column;
    final bool spot = parse?.range != null && line != null && column != null;
    return Semantics(
      identifier: 'settings-config-error',
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.remBg,
          borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusMd),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 9,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: ZanshinIcon(ZI.conflict, size: ZsIconSize.sm, color: colors.rem),
              ),
              Expanded(
                child: _SaveErrorText(
                  page: page,
                  heading: spot ? s.settingsConfigNotSavedAt(line, column) : s.settingsConfigNotSaved,
                  spot: spot,
                ),
              ),
              if (spot && page.markedRange != null)
                ZsButton(label: s.settingsConfigShow, onPressed: page.show, identifier: 'settings-config-show'),
            ],
          ),
        ),
      ),
    );
  }
}

/// The refusal's text: its [heading], jj's message, and the help sentence when jj names the [spot].
class _SaveErrorText extends StatelessWidget {
  const _SaveErrorText({required this.page, required this.heading, required this.spot});

  final _ConfigFilePageController page;

  final String heading;

  /// Whether jj names the refusal's spot.
  final bool spot;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final ConfigParseFailure? parse = page.parse;
    final TextStyle body = ZsType.body.copyWith(fontSize: ZsType.fsMd, height: 1.45, color: colors.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: <Widget>[
        Text(
          heading,
          style: body.copyWith(
            fontWeight: FontWeight.w600,
            fontVariations: const <FontVariation>[FontVariation.weight(600)],
          ),
        ),
        Text(
          parse?.message ?? page.failure ?? '', // l10n-ignore: jj's text
          style: ZsType.id.copyWith(height: 1.55, color: colors.text),
        ),
        if (spot) Text(s.settingsConfigHelp, style: body.copyWith(color: colors.textMuted)),
      ],
    );
  }
}

/// The footer: the config keys' note, Revert and Save.
class _Footer extends StatelessWidget {
  const _Footer({required this.page});

  final _ConfigFilePageController page;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final bool dirty = page.dirty;
    return Row(
      spacing: 8,
      children: <Widget>[
        Expanded(
          child: Text(
            s.settingsConfigKey,
            style: ZsType.body.copyWith(fontSize: ZsType.fsSm, color: colors.textFaint),
          ),
        ),
        ZsButton(
          label: s.settingsConfigRevert,
          size: ZsButtonSize.md,
          onPressed: dirty ? page.revert : null,
          identifier: 'settings-config-revert',
        ),
        ZsButton(
          label: s.settingsConfigSave,
          size: ZsButtonSize.md,
          variant: ZsButtonVariant.primary,
          onPressed: dirty ? () => unawaited(page.save()) : null,
          identifier: 'settings-config-save',
        ),
      ],
    );
  }
}
