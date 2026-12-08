// SPDX-License-Identifier: MIT

//! Which alias is at fault when a revset does not resolve or fails on evaluation.
//!
//! jj-lib's parse errors carry the aliases they happened in; its resolution and evaluation errors do
//! not. The parsed text still has them, so [`AliasTrace`] tries the parts of the text on their own
//! and follows the part that fails.

use std::iter;
use std::path::PathBuf;

use jj_lib::config::StackedConfig;
use jj_lib::dsl_util::{expand_aliases, AliasId};
use jj_lib::id_prefix::IdPrefixContext;
use jj_lib::ref_name::WorkspaceNameBuf;
use jj_lib::repo::Repo;
use jj_lib::revset::{
    self, ExpressionKind, ExpressionNode, RevsetDiagnostics, RevsetEvaluationError, RevsetParseContext,
};
use jj_lib::workspace::Workspace;

use crate::config_fault::{self, ConfigFault, SettingText};
use crate::revset::{resolve_for_evaluation, with_parse_context, RevsetConfig, RevsetErrorKind};
use crate::{PreconditionError, RevsetError};

/// The text whose trace is the immutable set's own.
pub(crate) const IMMUTABLE_HEADS: &str = "immutable_heads()";

/// What a text is parsed with, and the config that says where each alias is set.
pub(crate) struct AliasTrace {
    workspace_root: PathBuf,
    workspace_name: WorkspaceNameBuf,
    /// The ONE alias map (+ `mine()`'s email) every expression of the call parses against.
    pub(crate) revset: RevsetConfig,
    pub(crate) config: StackedConfig,
}

/// How a revset failed. A failure of the commit backend is none: no text is at fault.
#[derive(Debug, PartialEq, Eq)]
pub(crate) enum Failure {
    /// A name does not resolve: [`RevsetError::ResolutionError`]'s text.
    Resolution(String),
    /// Every name resolves, but jj cannot evaluate the revset: jj's text.
    Evaluation(String),
}

/// A failure inside `immutable_heads()`.
pub(crate) struct ImmutableHeadsFailure {
    pub(crate) failure: Failure,
    /// The alias to repair; `None` when jj's defaults set every alias on the way.
    pub(crate) fault: Option<Box<ConfigFault>>,
}

impl AliasTrace {
    pub(crate) fn new(workspace: &Workspace, revset: RevsetConfig, config: &StackedConfig) -> Self {
        Self {
            workspace_root: workspace.workspace_root().to_owned(),
            workspace_name: workspace.workspace_name().to_owned(),
            revset,
            config: config.clone(),
        }
    }

    /// The failure of `text` over `repo`, when `immutable_heads()` causes it. `None` when another
    /// part of `text` does, or when `text` does not fail. `prefixes` as in
    /// [`resolve_for_evaluation`].
    pub(crate) fn immutable_heads_failure(
        &self,
        repo: &dyn Repo,
        prefixes: Option<&IdPrefixContext>,
        text: &str,
    ) -> Option<ImmutableHeadsFailure> {
        let (failure, way) = self.descend(repo, prefixes, text)?;
        let heads = way.iter().position(|id| id == IMMUTABLE_HEADS)?;
        let fault = to_repair(&failure, self.definitions(&way[heads..]));
        Some(ImmutableHeadsFailure { failure, fault })
    }

    /// The text to repair when the setting `top` fails over `repo`: `top` itself or an alias below it.
    /// `None` when jj's defaults set all of them, or when `top` does not fail. `prefixes` as in
    /// [`resolve_for_evaluation`].
    pub(crate) fn setting_fault(
        &self,
        repo: &dyn Repo,
        prefixes: Option<&IdPrefixContext>,
        top: SettingText,
    ) -> Option<Box<ConfigFault>> {
        let (failure, way) = self.descend(repo, prefixes, &top.text)?;
        to_repair(&failure, iter::once(top).chain(self.definitions(&way)))
    }

    /// The definitions of the aliases `ids`.
    fn definitions<'s>(&'s self, ids: &'s [String]) -> impl DoubleEndedIterator<Item = SettingText> + 's {
        ids.iter().map(|id| config_fault::revset_alias(&self.config, id))
    }

    /// How `text` fails over `repo`, and the aliases that lead to the part that does, outermost first.
    ///
    /// shortcut: the parts of `at_operation(op, x)` are tried at the current operation, so an alias
    /// in `x` that fails only at `op` is not found and the text that calls `at_operation` is named;
    /// upgrade when jj-lib reports the alias.
    fn descend(
        &self,
        repo: &dyn Repo,
        prefixes: Option<&IdPrefixContext>,
        text: &str,
    ) -> Option<(Failure, Vec<String>)> {
        let workspace = (self.workspace_root.as_path(), self.workspace_name.as_ref());
        with_parse_context(workspace, &self.revset, &[], |context| {
            let root = expand_aliases(revset::parse_program(text).ok()?, context.aliases_map).ok()?;
            let failure = failure_of(&root, &context, repo, prefixes)?;
            let mut way = Vec::new();
            let mut next = Some(&root);
            while let Some(node) = next {
                next = match &node.kind {
                    // An argument is the text of the alias that passes it.
                    ExpressionKind::AliasExpanded(AliasId::Parameter(_), argument) => {
                        way.pop();
                        Some(argument)
                    }
                    ExpressionKind::AliasExpanded(id, definition) => {
                        way.push(id.to_string());
                        Some(definition)
                    }
                    kind => parts(kind)
                        .into_iter()
                        .find(|part| failure_of(part, &context, repo, prefixes).as_ref() == Some(&failure)),
                };
            }
            Some((failure, way))
        })
    }

    /// The error of a precondition step that evaluated the immutable set over `repo` and failed with
    /// `reason`: a config error when the set itself fails so, otherwise a backend error.
    pub(crate) fn step_error(&self, repo: &dyn Repo, reason: String) -> PreconditionError {
        match self.immutable_heads_failure(repo, None, IMMUTABLE_HEADS) {
            Some(ImmutableHeadsFailure {
                failure: Failure::Evaluation(text),
                fault,
            }) if reason.contains(&text) => PreconditionError::Config {
                reason,
                hints: Vec::new(),
                fault,
            },
            _ => PreconditionError::Backend(reason),
        }
    }
}

/// The one of `texts`, outermost first, to repair for `failure`.
///
/// A missing name is repaired in the text that holds it, so the innermost text that the user set is
/// named. What fails on evaluation is no single word, so the outermost one is.
fn to_repair(failure: &Failure, texts: impl DoubleEndedIterator<Item = SettingText>) -> Option<Box<ConfigFault>> {
    let mut set_by_user = texts.filter_map(SettingText::user_fault);
    match failure {
        Failure::Resolution(_) => set_by_user.next_back(),
        Failure::Evaluation(_) => set_by_user.next(),
    }
}

/// How the expanded `node` fails on its own.
fn failure_of<'a>(
    node: &ExpressionNode<'a>,
    context: &RevsetParseContext<'a>,
    repo: &dyn Repo,
    prefixes: Option<&IdPrefixContext>,
) -> Option<Failure> {
    // jj-lib keeps the context that lowers a node private; a variable that stands for the node gets
    // it through the parser.
    let mut context = context.clone();
    context.local_variables.insert("x", node.clone());
    let expression = revset::parse(&mut RevsetDiagnostics::new(), "x", &context).ok()?;
    match resolve_for_evaluation(repo, &expression, prefixes) {
        Ok(resolved) => match resolved.evaluate() {
            Err(RevsetEvaluationError::Other(e)) => Some(Failure::Evaluation(e.to_string())),
            Err(RevsetEvaluationError::Backend(_)) | Ok(_) => None,
        },
        Err(RevsetError::ResolutionError { detail, .. }) if detail.kind == RevsetErrorKind::Backend => None,
        Err(e) => Some(Failure::Resolution(e.to_string())),
    }
}

/// The nodes directly below `kind`, in jj's order. Some are no revsets, such as the pattern in
/// `bookmarks(x)`; they do not fail as the call does, so the trace never enters them.
fn parts<'n, 'a>(kind: &'n ExpressionKind<'a>) -> Vec<&'n ExpressionNode<'a>> {
    match kind {
        ExpressionKind::Unary(_, arg) => vec![arg],
        ExpressionKind::Binary(_, lhs, rhs) => vec![lhs, rhs],
        ExpressionKind::UnionAll(nodes) => nodes.iter().collect(),
        ExpressionKind::FunctionCall(function) => function.args.iter().collect(),
        _ => Vec::new(),
    }
}
