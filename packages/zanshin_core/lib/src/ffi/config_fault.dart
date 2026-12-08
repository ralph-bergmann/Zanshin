// SPDX-License-Identifier: MIT

import 'config.dart' show ConfigScope;
import 'envelope_zanshin.ffi_generated.dart' as fbs;

/// The setting a `jj.config_error`, or a revset error of the graph, is about and
/// the file that sets it, or the file alone (mirrors `zanshin_jj::ConfigFault`),
/// so the UI can lead there: jj's own text often names neither.
final class ConfigFault {
  const ConfigFault({this.setting, this.path, this.scope, this.template});

  /// The dotted name as the file writes it: `templates.op_summary`,
  /// `revsets.log`, `revset-aliases.<declaration>` or
  /// `template-aliases.<declaration>`; `null` when the file itself is at fault:
  /// it is no valid TOML.
  final String? setting;

  /// The file that sets it, or the broken file; `null` for a value that comes
  /// from no file.
  final String? path;

  /// The scope whose config file [path] is when `configFileRead` opens it —
  /// [ConfigScope.user] or [ConfigScope.repo]; `null` for every other file.
  final ConfigScope? scope;

  /// Where a template is broken; `null` for a setting that is no template, or
  /// no string.
  final TemplateFault? template;
}

/// The text of a broken template, cut around the part jj refuses (mirrors
/// `zanshin_jj::TemplateFault`).
final class TemplateFault {
  const TemplateFault({required this.before, required this.faulty, required this.after, required this.reason});

  /// The text before the faulty part.
  final String before;

  /// The faulty part; empty only when jj does not say where it is.
  final String faulty;

  /// The text after the faulty part.
  final String after;

  /// jj's reason in one sentence, without the template's text or a position.
  final String reason;
}

/// Rebuild a [ConfigFault]; an ABSENT table is `null` (null for absence).
ConfigFault? decodeConfigFaultInternal(fbs.ConfigFault? fault) {
  if (fault == null) {
    return null;
  }
  final String? reason = fault.reason;
  return ConfigFault(
    setting: fault.setting,
    path: fault.path,
    scope: switch (fault.scope) {
      fbs.ConfigScope.Unspecified => null,
      fbs.ConfigScope.User => ConfigScope.user,
      fbs.ConfigScope.Repo => ConfigScope.repo,
      fbs.ConfigScope.Workspace => ConfigScope.workspace,
    },
    template: reason == null
        ? null
        : TemplateFault(
            before: fault.textBefore ?? '',
            faulty: fault.textFaulty ?? '',
            after: fault.textAfter ?? '',
            reason: reason,
          ),
  );
}
