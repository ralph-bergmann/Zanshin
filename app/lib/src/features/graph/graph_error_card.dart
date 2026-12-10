// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../jj_diagram.dart';
import '../../l10n/strings.dart';
import 'graph_shown_view.dart';

/// Why the graph could not be loaded, as a card over the old graph (DS components/overlays/graph-error.card.html):
/// glass like an island, at most 460 wide. A long message scrolls between the title and the buttons; a diagram of jj's
/// in it keeps its lines and scrolls sideways.
///
/// A broken template in jj's config gets its own title and shows the template with the faulty part marked. A config
/// file that is no TOML gets its own title too. Every other failure shows jj's message, and the setting and its file
/// when jj names them. [onOpenConfigFile] leads to that file. A failing [search] gets its own title, its text above jj's
/// message, and [onShowAll] and [onEditSearch] in place of the other buttons.
///
/// The gold button, [onEditSearch] or [onOpenConfigFile], is the default: ↩ runs it wherever the focus is in the card.
/// A card without one leaves ↩ to the focused button.
///
/// VoiceOver: a live region that says the title and the reason in words ([JjMessage.spoken]); the template and the reason
/// in the box are silent, so the reason is there once.
// WHY: Flutter needs a State for the message's ScrollController.
// ignore: extra_lints/avoid_stateful_widget
class GraphErrorCard extends StatefulWidget {
  /// The card for [error].
  const GraphErrorCard({required this.error, required VoidCallback this.onRetry, this.onOpenConfigFile, super.key})
    : search = null,
      onShowAll = null,
      onEditSearch = null;

  /// The card for [error] of the search [search].
  const GraphErrorCard.search({
    required this.error,
    required String this.search,
    required VoidCallback this.onShowAll,
    required VoidCallback this.onEditSearch,
    super.key,
  }) : onRetry = null,
       onOpenConfigFile = null;

  static const double _maxWidth = 460;

  /// What the load failed with.
  final ZanshinFfiException error;

  /// The text of the failing search; null when something else is at fault.
  final String? search;

  /// Loads the graph again.
  final VoidCallback? onRetry;

  /// Opens the broken file or the one that sets the broken setting; null for a file Zanshin does not edit: no button.
  final VoidCallback? onOpenConfigFile;

  /// Shows `all()` in place of [search].
  final VoidCallback? onShowAll;

  /// Leads to where [search] is edited.
  final VoidCallback? onEditSearch;

  @override
  State<GraphErrorCard> createState() => _GraphErrorCardState();
}

class _GraphErrorCardState extends State<GraphErrorCard> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZanshinFfiException error = widget.error;
    final String? search = widget.search;
    // A search with the text of `revsets.log` brings that setting too, but the search is what failed.
    final ConfigFault? fault = search == null ? error.configFault : null;
    final String title = switch (fault) {
      _ when search != null => strings.graphSearchFails,
      null => strings.graphLoadFailed,
      ConfigFault(setting: null) => strings.graphFileBroken,
      ConfigFault(:final String setting) => _isTemplate(setting) ? strings.graphSettingBroken : strings.graphLoadFailed,
    };
    // jj's TOML message ends with a line break, which would show as an empty line.
    final String reason = (fault?.template?.reason ?? error.context ?? error.code).trimRight();
    final Widget card = Semantics(
      container: true,
      explicitChildNodes: true,
      liveRegion: true,
      identifier: 'graph-error',
      label: '$title. ${JjMessage(reason).spoken}',
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: GraphErrorCard._maxWidth),
        child: ZsGlass(
          radius: ZsMetrics.of(context).radiusIsland,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: <Widget>[
              _Title(title),
              Flexible(
                child: ZsScrollArea(
                  controller: _scroll,
                  label: title,
                  child: SingleChildScrollView(
                    controller: _scroll,
                    child: _Details(fault: fault, search: search, reason: reason, hints: error.hints),
                  ),
                ),
              ),
              _Buttons(card: widget),
            ],
          ),
        ),
      ),
    );
    // No scope without a gold button: Retry keeps its own ↩.
    final VoidCallback? gold = widget.onEditSearch ?? widget.onOpenConfigFile;
    return gold == null ? card : ZsDefaultButtonScope(onDefault: gold, child: card);
  }
}

/// Whether [setting] holds a template, which jj reads at the start of every command.
bool _isTemplate(String setting) => setting.startsWith('templates.') || setting.startsWith('template-aliases.');

/// The error mark beside [title].
class _Title extends StatelessWidget {
  const _Title(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Row(
      spacing: 8,
      children: <Widget>[
        ZanshinIcon(ZI.alert, size: ZsIconSize.lg, color: colors.error),
        Expanded(
          // The card's own label says the title.
          child: ExcludeSemantics(
            child: Text(title, style: ZsType.dialogTitle.copyWith(color: colors.text)),
          ),
        ),
      ],
    );
  }
}

/// The sentence about the setting or the file, the box with jj's words and the file's path.
class _Details extends StatelessWidget {
  const _Details({required this.fault, required this.search, required this.reason, required this.hints});

  final ConfigFault? fault;
  final String? search;
  final String reason;
  final List<String> hints;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final AppLocalizations strings = context.l10n;
    final ConfigFault? fault = this.fault;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: <Widget>[
        if (fault != null)
          Text.rich(
            TextSpan(
              children: switch (fault.setting) {
                null => <InlineSpan>[TextSpan(text: strings.graphFileFault)],
                final String setting => slotSpans(
                  _isTemplate(setting) ? strings.graphTemplateFault(slot(0)) : strings.graphSettingFault(slot(0)),
                  <InlineSpan>[
                    TextSpan(
                      text: setting,
                      style: ZsType.id.copyWith(color: colors.text),
                    ),
                  ],
                ),
              },
            ),
            style: ZsType.body.copyWith(color: colors.textMuted),
          ),
        _Message(template: fault?.template, search: search, reason: reason, hints: hints),
        if (fault?.path case final path?)
          Text(
            path,
            style: ZsType.id.copyWith(color: colors.textDim),
          ),
      ],
    );
  }
}

/// The broken [template] with its faulty part marked or the failing [search], then jj's [reason] and [hints], on the
/// canvas colour.
class _Message extends StatelessWidget {
  const _Message({required this.template, required this.search, required this.reason, required this.hints});

  final TemplateFault? template;
  final String? search;
  final String reason;
  final List<String> hints;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final TextStyle muted = ZsType.id.copyWith(color: colors.textMuted);
    final TemplateFault? template = this.template;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.canvasBase,
        border: Border.all(color: colors.flBorder),
        borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusMd),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: <Widget>[
            // The card's own label says the reason, in words.
            if (template != null)
              ExcludeSemantics(
                child: Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(text: template.before),
                      TextSpan(
                        text: template.faulty,
                        style: TextStyle(
                          color: colors.error,
                          decoration: TextDecoration.underline,
                          decorationStyle: TextDecorationStyle.wavy,
                          decorationColor: colors.error,
                        ),
                      ),
                      TextSpan(text: template.after),
                    ],
                  ),
                  style: ZsType.id.copyWith(color: colors.text),
                ),
              ),
            if (search case final String search) Text(search, style: ZsType.id.copyWith(color: colors.text)),
            _Reason(reason, style: muted),
            for (final String hint in hints) Text(hint, style: muted),
          ],
        ),
      ),
    );
  }
}

/// jj's [reason], in which a diagram scrolls sideways and the words around it wrap. Silent: the card's own label says it.
class _Reason extends StatelessWidget {
  const _Reason(this.reason, {required this.style});

  final String reason;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      for (final JjMessagePart part in JjMessage(reason).parts)
        if (part.marker case final TextRange marker)
          JjDiagram(
            text: TextSpan(text: part.textIn(reason)),
            marker: marker,
            style: style,
          )
        else
          ExcludeSemantics(child: Text(part.textIn(reason), style: style)),
    ],
  );
}

/// The buttons [card] has a callback for: Retry and, with a file to open, Open config file; for a search `all()` and
/// Edit search.
class _Buttons extends StatelessWidget {
  const _Buttons({required this.card});

  final GraphErrorCard card;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final GraphErrorCard(
      :VoidCallback? onRetry,
      :VoidCallback? onOpenConfigFile,
      :VoidCallback? onShowAll,
      :VoidCallback? onEditSearch,
    ) = card;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          if (onRetry != null)
            ZsButton(
              label: strings.graphRetry,
              size: ZsButtonSize.md,
              onPressed: onRetry,
              identifier: 'graph.retry',
            ),
          if (onShowAll != null)
            ZsButton(
              label: GraphAllView.expression,
              size: ZsButtonSize.md,
              onPressed: onShowAll,
              identifier: 'graph.show-all',
            ),
          if (onEditSearch != null)
            ZsButton(
              label: strings.graphEditSearch,
              size: ZsButtonSize.md,
              variant: ZsButtonVariant.primary,
              onPressed: onEditSearch,
              identifier: 'graph.edit-search',
            ),
          if (onOpenConfigFile != null)
            ZsButton(
              label: strings.openConfigFile,
              size: ZsButtonSize.md,
              variant: ZsButtonVariant.primary,
              onPressed: onOpenConfigFile,
              identifier: 'graph.open-config-file',
            ),
        ],
      ),
    );
  }
}
