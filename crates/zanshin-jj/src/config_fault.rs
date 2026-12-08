// SPDX-License-Identifier: MIT

//! Which setting a config error is about, and which file sets it. A file that is no valid TOML sets
//! nothing, so there the file alone is named.
//!
//! jj's own messages often name neither: a template error shows only the template's text. The CLI
//! user finds the setting with `jj config list`; a GUI has to lead there.
//!
//! A template or a revset can fail inside an alias that another file sets. The error chain says
//! where: [`faulty_text`] follows it through the aliases and names the deepest text that the user
//! set, because jj's defaults are not theirs to repair. An error after the parse has no such chain;
//! [`crate::alias_trace`] finds the alias then.

use std::error::Error;
use std::path::PathBuf;

use jj_lib::config::{ConfigGetError, ConfigItem, ConfigNamePathBuf, ConfigSource, StackedConfig, ToConfigNamePath};
use jj_lib::fileset::{FilesetParseError, FilesetParseErrorKind};
use jj_lib::revset::{RevsetParseError, RevsetParseErrorKind};
use jj_lib::template_parser::{TemplateParseError, TemplateParseErrorKind};

use crate::config::ConfigEnv;
use crate::revset::{message_line, render_span};
use crate::ConfigScope;

/// The setting or the file a config error is about.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ConfigFault {
    /// The setting's dotted name as the file writes it: `templates.op_summary`, `revsets.log`,
    /// `revset-aliases.trunk()` or `template-aliases.f(x)`. `None` when [`Self::path`] as a whole is at fault: it is no valid
    /// TOML, so it sets nothing.
    pub setting: Option<String>,
    /// The file at fault; `None` for a value that comes from no file.
    pub path: Option<PathBuf>,
    /// The scope whose config file Zanshin opens for editing when it is [`Self::path`]: the user's
    /// or the repository's. `None` for every other file.
    pub scope: Option<ConfigScope>,
    /// Where the template is broken; `None` for a setting that is no template, or no string.
    pub template: Option<TemplateFault>,
}

/// The text of a broken template, cut around its faulty part, and why that part is wrong.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TemplateFault {
    /// The text before the faulty part.
    pub before: String,
    /// The faulty part; empty only when jj's error does not say where it is.
    pub faulty: String,
    /// The text after the faulty part.
    pub after: String,
    /// jj's reason, one sentence without the template's text or a position.
    pub reason: String,
}

impl ConfigFault {
    fn new(setting: Option<String>, path: Option<PathBuf>) -> Box<Self> {
        let scope = path
            .as_deref()
            .and_then(|path| crate::config::edit_scope(&ConfigEnv::from_env(), path));
        Box::new(Self {
            setting,
            path,
            scope,
            template: None,
        })
    }
}

/// The fault of a file that is no valid TOML.
pub(crate) fn of_file(path: PathBuf) -> Box<ConfigFault> {
    ConfigFault::new(None, Some(path))
}

/// The fault of a value with the wrong type.
pub(crate) fn of_type(err: &ConfigGetError) -> Option<Box<ConfigFault>> {
    match err {
        ConfigGetError::Type { name, source_path, .. } => {
            Some(ConfigFault::new(Some(name.clone()), source_path.clone()))
        }
        ConfigGetError::NotFound { .. } => None,
    }
}

/// The fault of a template that does not parse. `name` is the setting it was read from; `None` for
/// a text of jj's own, which can still fail in a user's alias.
pub(crate) fn of_template(
    config: &StackedConfig,
    name: Option<&'static str>,
    err: &TemplateParseError,
) -> Option<Box<ConfigFault>> {
    let top = name.map_or_else(SettingText::default, |name| setting(config, name));
    let (text, err) = faulty_text(config, top, err)?;
    let (before, faulty, after) = cut(&text.text, &err.to_string());
    let mut fault = text.user_fault()?;
    fault.template = Some(TemplateFault {
        before,
        faulty,
        after,
        reason: reason(err),
    });
    Some(fault)
}

/// The fault of a revset that does not parse, read from `top`.
pub(crate) fn of_revset(config: &StackedConfig, top: SettingText, err: &RevsetParseError) -> Option<Box<ConfigFault>> {
    faulty_text(config, top, err)?.0.user_fault()
}

/// One setting's text and the layer that sets it.
#[derive(Debug, Clone, Default)]
pub(crate) struct SettingText {
    name: String,
    pub(crate) text: String,
    path: Option<PathBuf>,
    /// Whether a layer other than jj's defaults sets it.
    by_user: bool,
}

impl SettingText {
    /// A text of Zanshin's own, which no setting holds but which can call a user's alias.
    pub(crate) fn unnamed(text: &str) -> Self {
        Self {
            text: text.to_owned(),
            ..Self::default()
        }
    }

    /// The fault that names this setting; `None` when jj's defaults set it.
    pub(crate) fn user_fault(self) -> Option<Box<ConfigFault>> {
        self.by_user.then(|| ConfigFault::new(Some(self.name), self.path))
    }
}

/// The effective value of the setting `name`.
pub(crate) fn setting(config: &StackedConfig, name: impl ToConfigNamePath) -> SettingText {
    let name: ConfigNamePathBuf = name.into_name_path().into();
    let found = config.layers().iter().rev().find_map(|layer| {
        let item = layer.look_up_item(&name).ok().flatten()?;
        Some(SettingText {
            name: name.to_string(),
            text: item.as_str().unwrap_or_default().to_owned(),
            path: layer.path.clone(),
            by_user: layer.source != ConfigSource::Default,
        })
    });
    found.unwrap_or_default()
}

/// The setting `name`, when `text` is its effective value: a caller that passes on what the config
/// says is not at fault, the setting is.
pub(crate) fn setting_with(config: &StackedConfig, name: &'static str, text: &str) -> Option<SettingText> {
    Some(setting(config, name)).filter(|found| found.text == text)
}

/// The setting `revsets.short-prefixes` is read from: itself, or `revsets.log` when it is absent.
pub(crate) fn short_prefixes(config: &StackedConfig) -> SettingText {
    let own = setting(config, "revsets.short-prefixes");
    if own.name.is_empty() {
        return setting(config, "revsets.log");
    }
    own
}

/// The effective definition of the revset alias jj names `id` in its errors.
pub(crate) fn revset_alias(config: &StackedConfig, id: &str) -> SettingText {
    alias::<RevsetParseError>(config, id)
}

/// The effective definition of the alias jj names `id` in its errors.
fn alias<E: DslError>(config: &StackedConfig, id: &str) -> SettingText {
    let found = config.layers().iter().rev().find_map(|layer| {
        let table = layer.look_up_table(E::ALIASES).ok().flatten()?;
        let (declaration, item) = table.iter().find(|(declaration, _)| declares(declaration, id))?;
        Some(SettingText {
            name: format!("{}.{declaration}", E::ALIASES),
            text: definition(item)?.to_owned(),
            path: layer.path.clone(),
            by_user: layer.source != ConfigSource::Default,
        })
    });
    found.unwrap_or_default()
}

/// An alias's definition: a string, or a table with a `definition` string.
pub(crate) fn definition(item: &ConfigItem) -> Option<&str> {
    match item.as_table_like() {
        Some(table) => table.get("definition").and_then(ConfigItem::as_str),
        None => item.as_str(),
    }
}

/// Whether `declaration` declares the alias jj's errors call `id`: both without white space and a
/// trailing comma, which jj's grammar ignores and its errors normalize (`f(a, b)` for `f(a,b)`).
fn declares(declaration: &str, id: &str) -> bool {
    let bare = |text: &str| text.split_whitespace().collect::<String>().replace(",)", ")");
    bare(declaration) == bare(id)
}

/// A parse error of a jj language with aliases.
pub(crate) trait DslError: Error + 'static {
    /// The config table of the language's aliases.
    const ALIASES: &'static str;
    /// The error inside the expansion this one reports.
    fn origin(&self) -> Option<&Self>;
    /// What this error's [`Self::origin`] points into.
    fn expansion(&self) -> Expansion<'_>;
}

/// The text an error's origin points into, relative to the error's own text.
pub(crate) enum Expansion<'a> {
    /// The definition of the named alias.
    Alias(&'a str),
    /// An argument: the text that calls the alias.
    Argument,
    /// The same text.
    None,
}

impl DslError for TemplateParseError {
    const ALIASES: &'static str = "template-aliases";

    fn origin(&self) -> Option<&Self> {
        self.origin()
    }

    fn expansion(&self) -> Expansion<'_> {
        match self.kind() {
            TemplateParseErrorKind::InAliasExpansion(id) => Expansion::Alias(id),
            TemplateParseErrorKind::InParameterExpansion(_) => Expansion::Argument,
            _ => Expansion::None,
        }
    }
}

impl DslError for RevsetParseError {
    const ALIASES: &'static str = "revset-aliases";

    fn origin(&self) -> Option<&Self> {
        self.origin()
    }

    fn expansion(&self) -> Expansion<'_> {
        match self.kind() {
            RevsetParseErrorKind::InAliasExpansion(id) => Expansion::Alias(id),
            RevsetParseErrorKind::InParameterExpansion(_) => Expansion::Argument,
            _ => Expansion::None,
        }
    }
}

/// The deepest text on `err`'s chain that the user set, with the error that points into it; `None`
/// when the chain only runs through jj's own texts. The chain starts in `top`.
fn faulty_text<'e, E: DslError>(config: &StackedConfig, top: SettingText, err: &'e E) -> Option<(SettingText, &'e E)> {
    let mut callers = vec![top];
    let mut found = None;
    let mut next = Some(err);
    while let (Some(err), Some(text)) = (next, callers.last()) {
        if text.by_user {
            found = Some((text.clone(), err));
        }
        match err.expansion() {
            Expansion::Alias(id) => callers.push(alias::<E>(config, id)),
            Expansion::Argument => {
                callers.pop();
            }
            Expansion::None => {}
        }
        next = err.origin();
    }
    found
}

/// `text` cut around the part pest's `render` marks. A mark without a width is widened to a visible
/// character, so there is always something to see; a mark that crosses lines ends with its first.
fn cut(text: &str, render: &str) -> (String, String, String) {
    let Some(span) = render_span(text, render) else {
        return (text.to_owned(), String::new(), String::new());
    };
    let mut start = span.offset as usize;
    let tail = &text[start..];
    let mut end = start
        + match span.length {
            Some(length) => length as usize,
            None if is_caret(render) => 0,
            None => tail.find('\n').unwrap_or(tail.len()),
        };
    if start == end {
        match tail.chars().next().filter(|c| !c.is_whitespace()) {
            Some(c) => end += c.len_utf8(),
            None => start = text[..start].rfind(|c: char| !c.is_whitespace()).unwrap_or(0),
        }
    }
    (
        text[..start].to_owned(),
        text[start..end].to_owned(),
        text[end..].to_owned(),
    )
}

/// Whether pest's `render` marks a position or a single character: a lone `^`.
fn is_caret(render: &str) -> bool {
    render
        .lines()
        .nth(3)
        .and_then(|line| line.split_once('|'))
        .is_some_and(|(gutter, marks)| gutter.trim().is_empty() && marks.trim() == "^")
}

/// `err` and its sources as one sentence: each level's message without its text and position.
fn reason(err: &(dyn Error + 'static)) -> String {
    let levels: Vec<String> = std::iter::successors(Some(err), |&e| e.source())
        .map(|e| {
            let render = e.to_string();
            let line = message_line(&render).unwrap_or_else(|| render.lines().next().unwrap_or_default());
            let label = if is_syntax_error(e) { "Syntax error: " } else { "" };
            format!("{label}{line}")
        })
        .collect();
    levels.join(": ")
}

fn is_syntax_error(err: &(dyn Error + 'static)) -> bool {
    let template = err.downcast_ref::<TemplateParseError>().map(TemplateParseError::kind);
    let revset = err.downcast_ref::<RevsetParseError>().map(RevsetParseError::kind);
    let fileset = err.downcast_ref::<FilesetParseError>().map(FilesetParseError::kind);
    matches!(template, Some(TemplateParseErrorKind::SyntaxError))
        || matches!(revset, Some(RevsetParseErrorKind::SyntaxError))
        || matches!(fileset, Some(FilesetParseErrorKind::SyntaxError))
}

#[cfg(test)]
mod tests {
    use jj_lib::config::{ConfigLayer, ConfigSource, StackedConfig};
    use jj_lib::template_parser::{parse_template, TemplateParseError};

    use super::{cut, declares, of_template, setting, short_prefixes};

    fn parse_error(text: &str) -> TemplateParseError {
        parse_template(text).expect_err(text)
    }

    /// The user's layer `toml` above jj's defaults.
    fn stack(toml: &str) -> StackedConfig {
        let mut config = StackedConfig::with_defaults();
        config.add_layer(ConfigLayer::parse(ConfigSource::User, toml).expect("toml"));
        config
    }

    /// There is always something to mark: a position without a width takes the character after it,
    /// or before white space and at the end of the text the last visible one before it.
    #[test]
    fn the_cut_marks_at_least_one_character() {
        let parts = |text: &str| {
            let (before, faulty, after) = cut(text, &parse_error(text).to_string());
            assert_eq!(format!("{before}{faulty}{after}"), text);
            faulty
        };
        assert_eq!(parts("nope("), "(");
        assert_eq!(parts("\"ü\" ) x"), ")");
        assert_eq!(parts("ü"), "ü");
        assert_eq!(parts("a ++ "), "+ ", "a space alone would show no mark");
        assert_eq!(
            parts("description.match(regex: \"x\")"),
            ":",
            "nor would one inside the text"
        );
        assert_eq!(parts("a ++\n(b"), "b");
        // A text the render does not come from: nothing to mark, nothing lost.
        assert_eq!(cut("a", "no position"), ("a".to_owned(), String::new(), String::new()));
    }

    /// The reason is one sentence; a text the user did not set has no fault.
    #[test]
    fn a_syntax_error_says_so_and_only_the_users_text_is_named() {
        let config = stack("templates.op_summary = 'nope('\n");
        let err = parse_error("nope(");
        let fault = of_template(&config, Some("templates.op_summary"), &err).expect("a fault");
        assert_eq!(fault.path, None, "the layer has no file");
        assert_eq!(
            fault.template.expect("a template").reason,
            "Syntax error: expected <argument>"
        );
        assert_eq!(of_template(&config, None, &err), None);
        assert!(setting(&config, "templates.nothing").user_fault().is_none());
    }

    #[test]
    fn an_alias_is_found_however_its_declaration_is_spaced() {
        assert!(declares("f( a,b, )", "f(a, b)"));
        assert!(!declares("f(a)", "f(a, b)"));
        assert!(!declares("f", "f()"));
    }

    /// Without `revsets.short-prefixes`, jj reads `revsets.log`, so that is the setting to repair.
    #[test]
    fn short_prefixes_falls_back_to_the_log_revset() {
        let name = |toml: &str| {
            short_prefixes(&stack(toml))
                .user_fault()
                .expect("set by the user")
                .setting
        };
        assert_eq!(name("revsets.log = '('\n").as_deref(), Some("revsets.log"));
        assert_eq!(
            name("[revsets]\nlog = '('\nshort-prefixes = '('\n").as_deref(),
            Some("revsets.short-prefixes")
        );
    }
}
