// SPDX-License-Identifier: MIT

import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:inject_annotation/inject_annotation.dart';
import 'package:zanshin_core/zanshin_core.dart' show Remote;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../jj_message_text.dart';
import '../../l10n/strings.dart';
import '../graph/graph_actions.dart' show shellQuote;
import '../graph/graph_layout.dart' show jjRefSymbol;
import '../shell/shell_toasts.dart' show toastSlot, toastSpan;
import 'settings_group.dart';
import 'settings_view_model.dart';

part 'settings_remotes_group.factory.dart';

/// Which form a row is.
enum _Mode { add, rename, url }

/// Settings › Project › Remotes (Story 11.18; DS components/settings/RemotesGroup.{jsx,prompt.md}, settings.css:56-90):
/// a row per remote — the name, the fetch URL (mono, one line, ellipsis, the URL as tooltip), the push URL when it
/// differs — with ••• (Rename… · Set URL… · Remove…), then Add remote…, then [children] (Fetch from, Push to, Check
/// for remote changes).
///
/// - **Forms:** Add, Rename and Set URL edit in the row: the fields on a 72 px label column, the exact command, jj's
///   refusal, Cancel and the verb (off until something would change). ↩ runs it wherever the focus is in the form, Esc
///   cancels and returns focus to the row's •••.
/// - **Remove** asks first: the window's sheet ([SettingsViewModel.askRemove]); its refusal shows under the row.
/// - **No rows:** a line says whether the project has no remote or jj refused to read them
///   ([SettingsViewModel.remotesRead]); nothing shows before the first answer.
/// - A credential never shows: every URL goes through [scrubRemoteUrl].
///
/// Identifiers: `settings-remote-<name>`, `settings-remote-more-<name>`, `settings-remote-add`, `settings-remote-form`,
/// `settings-remote-run`, `settings-remote-cancel`, `settings-remote-command`.
// WHY: Flutter needs a State for the rows' and Add remote…'s FocusNodes.
// ignore: extra_lints/avoid_stateful_widget
class SettingsRemotesGroup extends StatefulWidget {
  /// The remotes of [vm] above [children].
  @assistedInject
  const SettingsRemotesGroup({@assisted required this.vm, @assisted required this.children, @assisted super.key});

  /// The view model.
  final SettingsViewModel vm;

  /// The group's other rows.
  final List<Widget> children;

  @override
  State<SettingsRemotesGroup> createState() => _SettingsRemotesGroupState();
}

class _SettingsRemotesGroupState extends State<SettingsRemotesGroup> {
  late final _group = _RemotesController(widget.vm);

  @override
  void didUpdateWidget(SettingsRemotesGroup oldWidget) {
    super.didUpdateWidget(oldWidget);
    _group.vm = widget.vm;
  }

  @override
  void dispose() {
    _group.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _group,
    builder: (context, _) => _Rows(group: _group, children: widget.children),
  );
}

/// What the Remotes group does beside showing it: the open form, the open ••• menu, the rows' and Add remote…'s focus.
/// Notifies when a form or a menu opens or closes. A form whose remote leaves the list (its rename landed, or another
/// window removed it) closes.
class _RemotesController extends ChangeNotifier {
  _RemotesController(this._vm) {
    _vm.addListener(_remotesChanged);
  }

  final _more = <String, FocusNode>{};
  final _menus = <String, ZsMenuController>{};

  /// Add remote…'s focus.
  final add = FocusNode(debugLabel: 'add remote');

  SettingsViewModel _vm;

  /// The open form and the remote it edits (null for Add).
  ({_Mode mode, String? of})? form;

  /// The remote whose ••• menu is open.
  String? menuOpen;

  /// The view model; the group's State swaps it when it gets another one.
  SettingsViewModel get vm => _vm;

  set vm(SettingsViewModel next) {
    if (identical(next, _vm)) {
      return;
    }
    _vm.removeListener(_remotesChanged);
    _vm = next..addListener(_remotesChanged);
  }

  /// The ••• button's focus of the remote [name].
  FocusNode moreOf(String name) => _more.putIfAbsent(name, () => FocusNode(debugLabel: 'remote $name more'));

  /// The ••• menu of the remote [name].
  ZsMenuController menuOf(String name) => _menus.putIfAbsent(name, ZsMenuController.new);

  /// Opens the [mode] form, of the remote [of] (none for Add).
  void open(_Mode mode, [String? of]) {
    vm.clearRemoteNotes();
    form = (mode: mode, of: of);
    notifyListeners();
  }

  /// Closes the form; with [refocus] the focus returns to the row's ••• or to Add remote… after the frame.
  void close({bool refocus = false}) {
    final String? of = form?.of;
    form = null;
    notifyListeners();
    if (refocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) => (of == null ? add : moreOf(of)).requestFocus());
    }
  }

  /// The ••• menu of the remote [name] opened.
  void menuOpened(String name) {
    menuOpen = name;
    notifyListeners();
  }

  /// The ••• menu closed.
  void menuClosed() {
    menuOpen = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _vm.removeListener(_remotesChanged);
    for (final FocusNode node in _more.values) {
      node.dispose();
    }
    for (final ZsMenuController menu in _menus.values) {
      menu.dispose();
    }
    add.dispose();
    super.dispose();
  }

  /// The form's remote left the list: the form goes, so a remote later added under that name opens no form. A form
  /// whose run is still waiting cannot call its own done once the row is gone.
  void _remotesChanged() {
    final String? of = form?.of;
    if (of != null && !_vm.remoteList.any((remote) => remote.name == of)) {
      form = null;
      notifyListeners();
    }
  }
}

/// The group's rows: a row or form per remote, Add remote… or its form, then [children].
class _Rows extends StatelessWidget {
  const _Rows({required this.group, required this.children});

  final _RemotesController group;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final SettingsViewModel vm = group.vm;
    final List<Remote> remotes = vm.remoteList;
    final ({_Mode mode, String? of})? form = group.form;
    return SettingsGroup(
      title: s.settingsRemotes,
      children: <Widget>[
        if (vm.remotesRead case final bool read when remotes.isEmpty && form == null)
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  read ? s.settingsRemotesEmpty : s.remotesUnreadable,
                  style: ZsType.secondary.copyWith(color: colors.textDim),
                ),
              ),
            ),
          ),
        for (final Remote remote in remotes)
          if (form != null && form.mode != _Mode.add && form.of == remote.name)
            _FormRow(
              key: ValueKey<Object>((form.mode, remote.name)),
              vm: vm,
              mode: form.mode,
              remote: remote,
              onDone: group.close,
              onCancel: () => group.close(refocus: true),
            )
          else
            _RemoteRow(group: group, remote: remote),
        if (form != null && form.mode == _Mode.add)
          _FormRow(
            key: const ValueKey<String>('add'),
            vm: vm,
            mode: _Mode.add,
            onDone: group.close,
            onCancel: () => group.close(refocus: true),
          )
        else
          _AddRow(group: group),
        ...children,
      ],
    );
  }
}

/// A remote's row: the name, the fetch URL, the push URL when it differs, jj's note, and the ••• menu.
class _RemoteRow extends StatelessWidget {
  const _RemoteRow({required this.group, required this.remote});

  final _RemotesController group;
  final Remote remote;

  @override
  Widget build(BuildContext context) {
    final String name = remote.name;
    final RemoteOutcome? note = group.vm.remoteNotes[name];
    // A settings row at the density (DS density.css .zs-setrow).
    final double step = ZsMetrics.of(context).rowStep;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: 46 + step),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8 + step / 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 3,
                children: <Widget>[
                  _RemoteLabel(remote: remote),
                  if (note case final RemoteRefusal refusal) _Refusal(refusal: refusal),
                  if (note case final RemoteWarning warning) _Warning(warning: warning),
                ],
              ),
            ),
            _RemoteMenu(group: group, name: name),
          ],
        ),
      ),
    );
  }
}

/// A remote's name, its fetch URL and its push URL when it differs, read as one label.
class _RemoteLabel extends StatelessWidget {
  const _RemoteLabel({required this.remote});

  final Remote remote;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final String name = remote.name;
    final String? url = remote.url == null ? null : scrubRemoteUrl(remote.url!);
    final String? push = remote.pushUrl == null ? null : scrubRemoteUrl(remote.pushUrl!);
    return Semantics(
      container: true,
      identifier: 'settings-remote-$name',
      label: push == null
          ? s.settingsRemoteRow(name, url ?? s.settingsRemoteNoFetchUrl)
          : s.settingsRemoteRowPush(name, url ?? s.settingsRemoteNoFetchUrl, push),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 3,
          children: <Widget>[
            Text(name, style: ZsType.body.copyWith(height: 1.35, color: colors.text)),
            if (url != null)
              _UrlLine(url)
            else
              Text(
                s.settingsRemoteNoFetchUrl,
                style: ZsType.meta.copyWith(fontSize: ZsType.fsId, color: colors.textFaint),
              ),
            if (push != null) _UrlLine(push, lead: s.settingsRemotePushLabel),
          ],
        ),
      ),
    );
  }
}

/// A remote's ••• menu: Rename, Set URL and Remove the remote [name].
class _RemoteMenu extends StatelessWidget {
  const _RemoteMenu({required this.group, required this.name});

  final _RemotesController group;
  final String name;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final SettingsViewModel vm = group.vm;
    ZsMenuItem item(String label, String cmd, String id, VoidCallback run) =>
        ZsMenuItem(label: label, cmd: cmd, identifier: id, onSelected: run);
    return Transform.translate(
      offset: const Offset(6, -2),
      child: ZsMenuAnchor(
        controller: group.menuOf(name),
        semanticLabel: s.settingsRemoteMore(name),
        onOpen: () => group.menuOpened(name),
        onClose: group.menuClosed,
        entries: <ZsMenuEntry>[
          item(
            s.settingsRemoteRenameItem,
            'jj git remote rename', // l10n-ignore: jj command
            'settings-remote-rename-$name',
            () => group.open(_Mode.rename, name),
          ),
          item(
            s.settingsRemoteSetUrlItem,
            'jj git remote set-url', // l10n-ignore: jj command
            'settings-remote-set-url-$name',
            () => group.open(_Mode.url, name),
          ),
          const ZsMenuSeparator(),
          item(
            s.settingsRemoteRemoveItem,
            'jj git remote remove', // l10n-ignore: jj command
            'settings-remote-remove-$name',
            () => vm.askRemove(name),
          ),
        ],
        builder: (context, controller) => ZsIconButton(
          icon: ZI.more,
          label: s.settingsRemoteMore(name),
          size: ZsIconButtonSize.sm,
          active: group.menuOpen == name,
          focusNode: group.moreOf(name),
          identifier: 'settings-remote-more-$name',
          onPressed: controller.open,
        ),
      ),
    );
  }
}

/// A remote's URL on one line, ellipsized, the whole URL in the tooltip; [lead] names it before the URL.
class _UrlLine extends StatelessWidget {
  const _UrlLine(this.text, {this.lead});

  final String text;
  final String? lead;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String? lead = this.lead;
    return ZsTooltip(
      message: text,
      child: Text.rich(
        TextSpan(
          children: <InlineSpan>[
            if (lead != null) ...<InlineSpan>[
              TextSpan(
                text: lead,
                style: ZsType.meta.copyWith(fontSize: ZsType.fsXs, color: colors.textFaint),
              ),
              const WidgetSpan(child: SizedBox(width: 6)),
            ],
            TextSpan(text: text),
          ],
        ),
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: ZsType.id.copyWith(height: 1.45, color: colors.textDim),
      ),
    );
  }
}

/// Add remote…: a full-width row opening the Add form.
class _AddRow extends StatelessWidget {
  const _AddRow({required this.group});

  final _RemotesController group;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return ZsTooltip(
      message: s.tipAddRemote,
      cmd: 'jj git remote add', // l10n-ignore: jj command
      child: ZsControlCore(
        identifier: 'settings-remote-add',
        focusNode: group.add,
        onActivate: () => group.open(_Mode.add),
        ring: ZsRingPlacement.inside,
        semantics: SemanticsProperties(button: true, label: s.settingsRemoteAdd),
        builder: (context, status) {
          final Color ink = status.hovered || status.pressed ? colors.text : colors.textMuted;
          return ColoredBox(
            color: status.pressed
                ? colors.flPress
                : status.hovered
                ? colors.flOn
                : const Color(0x00000000),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  spacing: 7,
                  children: <Widget>[
                    ZanshinIcon(ZI.plus, size: ZsIconSize.sm, color: ink),
                    Text(
                      s.settingsRemoteAdd,
                      style: ZsType.control.copyWith(
                        fontWeight: FontWeight.w400,
                        fontVariations: const <FontVariation>[FontVariation.weight(400)],
                        color: ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A row as a form (`--fl-on`): the head, the fields, the command well, jj's refusal, Cancel and the verb.
// WHY: Flutter needs a State for the form's text controllers and its first field's FocusNode.
// ignore: extra_lints/avoid_stateful_widget
class _FormRow extends StatefulWidget {
  const _FormRow({
    required this.vm,
    required this.mode,
    required this.onDone,
    required this.onCancel,
    this.remote,
    super.key,
  });

  final SettingsViewModel vm;
  final _Mode mode;
  final Remote? remote;
  final VoidCallback onDone;
  final VoidCallback onCancel;

  @override
  State<_FormRow> createState() => _FormRowState();
}

class _FormRowState extends State<_FormRow> {
  late final _FormController _form;

  @override
  void initState() {
    super.initState();
    _form = _FormController(mode: widget.mode, remote: widget.remote);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _form.first.requestFocus();
      if (widget.mode == _Mode.rename) {
        final ZsTextEditingController name = _form.name;
        name.selection = TextSelection(baseOffset: 0, extentOffset: name.text.length);
      }
    });
  }

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _form,
    builder: (context, _) => _FormView(
      form: _form,
      vm: widget.vm,
      mode: widget.mode,
      remote: widget.remote,
      onDone: widget.onDone,
      onCancel: widget.onCancel,
    ),
  );
}

/// What a form row does beside showing it: its fields, the command they make with the row's remote, the run and jj's
/// refusal. Notifies when a field changes, the run starts or ends, or jj refuses.
class _FormController extends ChangeNotifier {
  /// The [mode] form, its fields filled from [remote] (none for Add).
  _FormController({required this.mode, required Remote? remote}) {
    // A URL holding a credential starts empty: its scrubbed form is the placeholder.
    String keep(String? url) => mode == _Mode.url && url != null && !remoteUrlHasCredential(url) ? url : '';
    name = ZsTextEditingController(text: mode == _Mode.rename ? remote?.name ?? '' : '');
    url = ZsTextEditingController(text: keep(remote?.url));
    push = ZsTextEditingController(text: keep(remote?.pushUrl));
  }

  /// A Set URL side: the trimmed text when it is non-empty and differs from [was], else null (it stays).
  static String? _side(String text, String? was) {
    final String t = text.trim();
    return t.isNotEmpty && t != was ? t : null;
  }

  /// Which form it is; a row keeps its mode (it is keyed by it).
  final _Mode mode;

  late final ZsTextEditingController name;
  late final ZsTextEditingController url;
  late final ZsTextEditingController push;

  /// The first field's focus.
  final first = FocusNode(debugLabel: 'remote form');

  /// jj's refusal of the last run, until a field changes.
  RemoteRefusal? refusal;

  /// Whether jj runs the form's command.
  var running = false;

  var _disposed = false;

  /// The command the fields make for [remote] (none for Add).
  RemoteOp op(Remote? remote) {
    final String typedName = name.text.trim();
    final String typedPush = push.text.trim();
    return switch (mode) {
      _Mode.add => RemoteAdd(typedName, url: url.text.trim(), pushUrl: typedPush.isEmpty ? null : typedPush),
      _Mode.rename => RemoteRename(remote!.name, typedName),
      _Mode.url => RemoteSetUrl(
        remote!.name,
        url: _side(url.text, remote.url),
        pushUrl: _side(push.text, remote.pushUrl ?? remote.url),
      ),
    };
  }

  /// Whether the command for [remote] would change something.
  bool ready(Remote? remote) => switch (op(remote)) {
    RemoteAdd(:final String name, :final String url) => name.isNotEmpty && url.isNotEmpty,
    RemoteRename(:final String name, :final String newName) => newName.isNotEmpty && newName != name,
    RemoteSetUrl(:final String? url, :final String? pushUrl) => url != null || pushUrl != null,
    RemoteRemove() => true,
  };

  /// Runs the command for [remote] through [vm]; a refusal shows under the fields, anything else calls [onDone].
  Future<void> run({required SettingsViewModel vm, required Remote? remote, required VoidCallback onDone}) async {
    if (!ready(remote) || running) {
      return;
    }
    running = true;
    notifyListeners();
    RemoteOutcome? outcome;
    try {
      outcome = await vm.runRemote(op(remote));
    } finally {
      if (!_disposed) {
        running = false;
        notifyListeners();
      }
    }
    if (_disposed) {
      return;
    }
    if (outcome case final RemoteRefusal refused) {
      refusal = refused;
      notifyListeners();
    } else {
      onDone();
    }
  }

  /// A field changed: the refusal goes.
  void edited(String _) {
    refusal = null;
    notifyListeners();
  }

  @override
  void dispose() {
    name.dispose();
    url.dispose();
    push.dispose();
    first.dispose();
    _disposed = true;
    super.dispose();
  }
}

/// Esc cancels the form ([onCancel]).
KeyEventResult _escape(KeyEvent event, VoidCallback onCancel) {
  if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
    onCancel();
    return KeyEventResult.handled;
  }
  return KeyEventResult.ignored;
}

/// A form row's content: the [mode] form of [remote] (none for Add), run through [vm].
class _FormView extends StatelessWidget {
  const _FormView({
    required this.form,
    required this.vm,
    required this.mode,
    required this.remote,
    required this.onDone,
    required this.onCancel,
  });

  final _FormController form;
  final SettingsViewModel vm;
  final _Mode mode;
  final Remote? remote;
  final VoidCallback onDone;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: 'settings-remote-form',
    container: true,
    explicitChildNodes: true,
    child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, event) => _escape(event, onCancel),
      child: ColoredBox(
        color: ZsColors.of(context).flOn,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: <Widget>[
              _FormHead(mode: mode, remote: remote),
              _FormBody(form: form, vm: vm, mode: mode, remote: remote, onDone: onDone, onCancel: onCancel),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The form's heading: "Add remote", or the remote's name and what the [mode] does to it.
class _FormHead extends StatelessWidget {
  const _FormHead({required this.mode, required this.remote});

  final _Mode mode;
  final Remote? remote;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final String head = switch (mode) {
      _Mode.add => s.settingsRemoteAddTitle,
      _ => remote!.name,
    };
    final String? what = switch (mode) {
      _Mode.add => null,
      _Mode.rename => s.settingsRemoteRenameTitle,
      _Mode.url => s.settingsRemoteSetUrlTitle,
    };
    return Text.rich(
      TextSpan(
        text: head,
        children: <InlineSpan>[
          if (what != null)
            TextSpan(
              text: '  $what',
              style: ZsType.meta.copyWith(fontSize: ZsType.fsId, color: colors.textDim),
            ),
        ],
      ),
      style: ZsType.body.copyWith(height: 1.35, color: colors.text),
    );
  }
}

/// The form's fields for its [mode], the command they make, jj's refusal, Cancel and the run button. The run button is
/// the default: ↩ runs it wherever the focus is in the form, Cancel included, and nothing while it is off or runs.
class _FormBody extends StatelessWidget {
  const _FormBody({
    required this.form,
    required this.vm,
    required this.mode,
    required this.remote,
    required this.onDone,
    required this.onCancel,
  });

  final _FormController form;
  final SettingsViewModel vm;
  final _Mode mode;
  final Remote? remote;
  final VoidCallback onDone;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final Remote? remote = this.remote;
    void run() => unawaited(form.run(vm: vm, remote: remote, onDone: onDone));
    final RemoteRefusal? refusal = form.refusal;
    final marks = refusal != null;
    final bool ready = form.ready(remote);
    return ZsDefaultButtonScope(
      onDefault: ready && !form.running ? run : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: <Widget>[
          switch (mode) {
            _Mode.add => _AddFields(form: form, onRun: run, marks: marks),
            _Mode.rename => _RenameField(form: form, onRun: run, remote: remote, marks: marks),
            _Mode.url => _UrlFields(form: form, onRun: run, remote: remote!),
          },
          _FormCommand(command: form.op(remote).command),
          if (refusal != null)
            Padding(
              padding: const EdgeInsets.only(left: 82),
              child: _Refusal(refusal: refusal),
            ),
          _FormButtons(mode: mode, busy: form.running, onCancel: onCancel, onRun: ready ? run : null),
        ],
      ),
    );
  }
}

/// The jj [command] the form runs, under the fields.
class _FormCommand extends StatelessWidget {
  const _FormCommand({required this.command});

  final String command;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 82),
      child: Semantics(
        identifier: 'settings-remote-command',
        container: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.codeBg,
            border: Border.all(color: colors.flBorder),
            borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusMd),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Text(command, style: ZsType.id.copyWith(height: 1.55, color: colors.textMuted)),
          ),
        ),
      ),
    );
  }
}

/// Cancel and the [mode]'s run button ([busy] while it runs; off while [onRun] is null).
class _FormButtons extends StatelessWidget {
  const _FormButtons({required this.mode, required this.busy, required this.onCancel, required this.onRun});

  final _Mode mode;
  final bool busy;
  final VoidCallback onCancel;
  final VoidCallback? onRun;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        spacing: 8,
        children: <Widget>[
          ZsButton(
            label: s.settingsRemoteCancel,
            size: ZsButtonSize.md,
            identifier: 'settings-remote-cancel',
            onPressed: onCancel,
          ),
          ZsButton(
            label: switch (mode) {
              _Mode.add => s.settingsRemoteAddVerb,
              _Mode.rename => s.settingsRemoteRenameVerb,
              _Mode.url => s.settingsRemoteSetUrlVerb,
            },
            variant: ZsButtonVariant.primary,
            size: ZsButtonSize.md,
            busy: busy,
            identifier: 'settings-remote-run',
            onPressed: onRun,
          ),
        ],
      ),
    );
  }
}

/// The Add form's fields: Name (marked when jj refused, [marks]), URL and Push URL; ↩ runs the form ([onRun]).
class _AddFields extends StatelessWidget {
  const _AddFields({required this.form, required this.onRun, required this.marks});

  final _FormController form;
  final VoidCallback onRun;
  final bool marks;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: <Widget>[
        _Field(
          form: form,
          onRun: onRun,
          label: s.settingsRemoteName,
          controller: form.name,
          first: true,
          placeholder: 'upstream', // l10n-ignore: example remote name
          error: marks,
        ),
        _Field(
          form: form,
          onRun: onRun,
          label: s.settingsRemoteUrl,
          controller: form.url,
          mono: true,
          placeholder: 'https://github.com/owner/repo.git', // l10n-ignore: example URL
        ),
        _Field(
          form: form,
          onRun: onRun,
          label: s.settingsRemotePushUrl,
          controller: form.push,
          mono: true,
          placeholder: s.settingsRemoteSameAsUrl,
          hint: s.settingsRemoteAddPushHint,
        ),
      ],
    );
  }
}

/// The Rename form's New name field for [remote], marked when jj refused ([marks]); ↩ runs the form ([onRun]).
class _RenameField extends StatelessWidget {
  const _RenameField({required this.form, required this.onRun, required this.remote, required this.marks});

  final _FormController form;
  final VoidCallback onRun;

  /// The remote being renamed; never null in the Rename form.
  final Remote? remote;
  final bool marks;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final String typedName = form.name.text.trim();
    return _Field(
      form: form,
      onRun: onRun,
      label: s.settingsRemoteNewName,
      controller: form.name,
      first: true,
      error: marks,
      hint: s.settingsRemoteRenameHint(
        'main@${jjRefSymbol(remote!.name)}', // l10n-ignore: example bookmark
        'main@${typedName.isEmpty ? '…' : jjRefSymbol(typedName)}', // l10n-ignore: example bookmark
      ),
    );
  }
}

/// The Set URL form's fields for [remote]: URL and Push URL, each showing the URL it keeps; ↩ runs the form
/// ([onRun]).
class _UrlFields extends StatelessWidget {
  const _UrlFields({required this.form, required this.onRun, required this.remote});

  /// [url] without its credential when it holds one, else null.
  static String? _scrubbed(String? url) => remoteUrlHasCredential(url) ? scrubRemoteUrl(url!) : null;

  final _FormController form;
  final VoidCallback onRun;
  final Remote remote;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: <Widget>[
        _Field(
          form: form,
          onRun: onRun,
          label: s.settingsRemoteUrl,
          controller: form.url,
          first: true,
          mono: true,
          placeholder: _scrubbed(remote.url),
          hint: remoteUrlHasCredential(remote.url) ? s.settingsRemoteCredentialHint : null,
        ),
        _Field(
          form: form,
          onRun: onRun,
          label: s.settingsRemotePushUrl,
          controller: form.push,
          mono: true,
          placeholder: remote.pushUrl == null ? s.settingsRemoteSameAsUrl : _scrubbed(remote.pushUrl),
          hint: remote.pushUrl == null ? null : s.settingsRemotePushKeepHint,
        ),
      ],
    );
  }
}

/// A form field on the 72 px label column, its [hint] under it; ↩ runs the form ([onRun]).
class _Field extends StatelessWidget {
  const _Field({
    required this.form,
    required this.onRun,
    required this.label,
    required this.controller,
    this.first = false,
    this.mono = false,
    this.error = false,
    this.placeholder,
    this.hint,
  });

  final _FormController form;
  final VoidCallback onRun;
  final String label;
  final ZsTextEditingController controller;

  /// Whether it takes the form's first focus.
  final bool first;
  final bool mono;

  /// Whether jj's refusal marks it.
  final bool error;
  final String? placeholder;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String? hint = this.hint;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: <Widget>[
        SizedBox(
          width: 72,
          height: 30,
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              label,
              textAlign: TextAlign.right,
              style: ZsType.secondary.copyWith(color: colors.textMuted),
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 4,
            children: <Widget>[
              ZsTextField(
                controller: controller,
                focusNode: first ? form.first : null,
                mono: mono,
                label: label,
                placeholder: placeholder,
                error: error ? '' : null,
                onChanged: form.edited,
                onSubmitted: (_) => onRun(),
              ),
              if (hint != null) Text(hint, style: ZsType.meta.copyWith(height: 1.4, color: colors.textDim)),
            ],
          ),
        ),
      ],
    );
  }
}

/// jj's refusal in `--warn` with the conflict mark, then the help sentence; an alert (DS `.zs-rem-err`).
class _Refusal extends StatelessWidget {
  const _Refusal({required this.refusal});

  final RemoteRefusal refusal;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations s = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final TextStyle help = ZsType.meta.copyWith(fontSize: ZsType.fsId, height: 1.45, color: colors.textMuted);
    final InlineSpan? helpText = switch (refusal.help) {
      null => null,
      RemoteHelp.reservedName => TextSpan(text: s.settingsRemoteReservedHelp),
      RemoteHelp.nonstandardConfig => toastSpan(s.settingsRemoteNonstandardHelp(toastSlot(0)), <InlineSpan>[
        TextSpan(
          text: 'git remote remove ${shellQuote(refusal.name ?? '')}', // l10n-ignore: git's command
          style: ZsType.id.copyWith(fontSize: ZsType.fsSm, color: colors.text),
        ),
      ]),
    };
    return Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 3,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: ZanshinIcon(ZI.conflict, size: ZsIconSize.sm, color: colors.warn),
                ),
                Expanded(
                  child: JjMessageText(
                    refusal.message,
                    style: ZsType.secondary.copyWith(height: 1.45, color: colors.warn),
                  ),
                ),
              ],
            ),
            if (helpText != null)
              Padding(
                padding: const EdgeInsets.only(left: 18),
                child: Text.rich(helpText, style: help),
              ),
          ],
        ),
      ),
    );
  }
}

/// Add's duplicate-URL warning under the new row: jj's message in `--warn`, then jj's hint (DS `.zs-rem-warn`).
class _Warning extends StatelessWidget {
  const _Warning({required this.warning});

  final RemoteWarning warning;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: ZanshinIcon(ZI.conflict, size: ZsIconSize.sm, color: colors.warn),
            ),
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: warning.message,
                  children: <InlineSpan>[
                    const TextSpan(text: ' '),
                    TextSpan(
                      text: warning.hint,
                      style: TextStyle(color: colors.textDim),
                    ),
                  ],
                ),
                style: ZsType.meta.copyWith(fontSize: ZsType.fsId, height: 1.45, color: colors.warn),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
