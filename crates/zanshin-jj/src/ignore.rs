// SPDX-License-Identifier: MIT

//! `ignore.rs` — composes an ignore rule for a file or folder, says which tracked files it matches,
//! and writes it to one of the ignore files jj reads.
//!
//! The rules are composed here and not in the UI, so the tests that jj reads an escaped name as
//! that name run on the code the app uses. What a rule matches comes from [`GitIgnoreFile`], the
//! reader jj's snapshot uses, never from a matcher of our own.

use std::collections::HashSet;
use std::fs::{self, OpenOptions};
use std::io::{self, Write as _};
use std::path::{Path, PathBuf};
use std::sync::Arc;

use jj_lib::gitignore::GitIgnoreFile;
use jj_lib::matchers::{FilesMatcher, Matcher as _, PrefixMatcher};
use jj_lib::repo::Repo as _;
use jj_lib::repo_path::{RepoPath, RepoPathBuf, RepoPathComponent};
use jj_lib::workspace::Workspace;

use crate::mutate::{be, MutateError};
use crate::wc_ops;

/// The ignore file a rule goes to.
// Member order mirrors the wire enum in `schemas/envelope.fbs` — APPEND only.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum IgnorePlace {
    /// `.gitignore` in the workspace root.
    Project,
    /// `.gitignore` in the folder that holds the file or folder to ignore.
    Folder,
    /// The Git directory's `info/exclude`.
    InfoExclude,
    /// The global excludes file: `core.excludesFile`, else `git/ignore` in the user's config folder.
    Global,
}

/// What a composed rule ignores.
// Member order mirrors the wire enum in `schemas/envelope.fbs` — APPEND only.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum IgnoreChoice {
    /// Only the file.
    File,
    /// Every file with the file's name.
    Name,
    /// Every file with the file's extension.
    Extension,
    /// The files with the file's extension directly in the file's folder.
    ExtensionHere,
    /// The folder: the one given, or the one that holds the given file.
    Folder,
    /// Every file with the file's last two extensions (`*.g.dart`).
    DoubleExtension,
}

/// One ignore file a rule can go to.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct IgnoreTarget {
    /// Which of the places it is.
    pub place: IgnorePlace,
    /// Its path to show: relative to the workspace root when it is inside, else with `~` for the
    /// home folder, else absolute.
    pub path: String,
}

/// The rule that makes `choice` hold when it stands in the file of `place`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct IgnoreRule {
    /// What it ignores.
    pub choice: IgnoreChoice,
    /// The ignore file it is written for: an anchored rule starts at that file's folder.
    pub place: IgnorePlace,
    /// The line, escaped, without its line break.
    pub rule: String,
}

/// The ways to ignore one file or folder ([`crate::Repo::ignore_options`]).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct IgnoreOptions {
    /// The ignore files a rule can go to.
    pub targets: Vec<IgnoreTarget>,
    /// The rule of every fitting choice at every place. A pair that is missing does not fit.
    pub rules: Vec<IgnoreRule>,
}

/// A tracked file of `@` that a rule matches ([`crate::Repo::ignore_matches`]).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct IgnoreMatch {
    /// Repo-relative path in jj's internal (`/`-separated) form.
    pub path: String,
    /// Whether a parent of `@` has the file too.
    pub committed: bool,
}

/// Why [`crate::Repo::ignore`] failed.
#[derive(Debug, thiserror::Error)]
#[error("{error}")]
pub struct IgnoreError {
    /// The refusal itself.
    pub error: MutateError,
    /// Why the rule still stands in the ignore file, as a sentence; `None` when the file is as it
    /// was before the call.
    pub rule_kept: Option<String>,
}

impl From<MutateError> for IgnoreError {
    fn from(error: MutateError) -> Self {
        Self { error, rule_kept: None }
    }
}

/// Parses the file or folder to ignore, which must lie below the workspace root.
fn parse_path(workspace: &Workspace, path: &str) -> Result<RepoPathBuf, MutateError> {
    let path = wc_ops::parse_paths(workspace, &[path.to_owned()], "ignore")?.swap_remove(0);
    if path.is_root() {
        return Err(MutateError::invalid("the project's folder itself cannot be ignored"));
    }
    Ok(path)
}

/// Refuses a rule that is not exactly one line of an ignore file.
///
/// # Errors
///
/// [`MutateError::InvalidInput`] when `rule` is blank, holds a line feed or ends in a carriage
/// return, which a reader takes for a part of the line break.
pub(crate) fn check_rule(rule: &str) -> Result<(), MutateError> {
    if rule.trim().is_empty() {
        return Err(MutateError::invalid("an ignore rule must not be blank"));
    }
    if rule.contains('\n') || rule.ends_with('\r') {
        return Err(MutateError::invalid("an ignore rule must be one line"));
    }
    Ok(())
}

/// The ignore files a rule for `path` can go to, in the order they are offered.
fn targets(workspace: &Workspace, path: &RepoPath) -> Result<Vec<(IgnorePlace, PathBuf)>, MutateError> {
    let root = workspace.workspace_root();
    let base = wc_ops::base_ignore_files(workspace)?;
    let folder = path
        .parent()
        .filter(|folder| !folder.is_root())
        .map(|folder| folder.to_fs_path(root))
        .transpose()
        .map_err(be)?;
    Ok([
        (IgnorePlace::Project, Some(root.join(".gitignore"))),
        (IgnorePlace::Folder, folder.map(|folder| folder.join(".gitignore"))),
        (IgnorePlace::InfoExclude, base.info_exclude),
        // An empty `core.excludesFile` names the workspace root. jj reads regular files only.
        (
            IgnorePlace::Global,
            base.global.filter(|file| !file.exists() || file.is_file()),
        ),
    ]
    .into_iter()
    .filter_map(|(place, file)| Some((place, file?)))
    .collect())
}

/// The file of `place` for `path`.
fn target(workspace: &Workspace, path: &RepoPath, place: IgnorePlace) -> Result<PathBuf, MutateError> {
    targets(workspace, path)?
        .into_iter()
        .find_map(|(offered, file)| (offered == place).then_some(file))
        .ok_or_else(|| MutateError::invalid(format!("this project has no ignore file for {place:?}")))
}

/// Whether jj skips the file of `place` because it is a link. It reads the other places' files
/// through one.
fn is_skipped_link(place: IgnorePlace, file: &Path) -> bool {
    matches!(place, IgnorePlace::Project | IgnorePlace::Folder) && file.is_symlink()
}

/// `file` as the user knows it: from the workspace root, else from the home folder.
fn shown_path(workspace: &Workspace, file: &Path) -> String {
    if let Ok(inside) = file.strip_prefix(workspace.workspace_root()) {
        return inside.display().to_string();
    }
    let home = crate::config::ConfigEnv::from_env().home_dir;
    home.and_then(|home| file.strip_prefix(home).ok().map(|rest| format!("~/{}", rest.display())))
        .unwrap_or_else(|| file.display().to_string())
}

/// `name` with every character that has a meaning inside a pattern escaped.
fn escaped(name: &str) -> String {
    name.chars()
        .flat_map(|c| {
            matches!(c, '\\' | '*' | '?' | '[')
                .then_some('\\')
                .into_iter()
                .chain([c])
        })
        .collect()
}

/// The last dot of `name` and what follows; `None` for `Makefile`, `.env` and `a.`.
fn extension(name: &str) -> Option<&str> {
    let dot = name.rfind('.')?;
    (dot > 0 && dot + 1 < name.len()).then(|| &name[dot..])
}

/// The last two extensions of `name`; `None` when it has fewer. A part that does not start with a
/// letter is no extension: in `notes.1.2.txt` it belongs to a number.
fn double_extension(name: &str) -> Option<&str> {
    let stem = name.strip_suffix(extension(name)?)?;
    let first = extension(stem)?;
    first[1..]
        .starts_with(char::is_alphabetic)
        .then(|| &name[stem.len() - first.len()..])
}

/// The rule that ignores `choice` of `path` from the ignore file of `place`; `None` when the
/// choice does not exist for this path there.
fn compose(path: &RepoPath, folder: bool, choice: IgnoreChoice, place: IgnorePlace) -> Option<String> {
    let (parent, name) = path.split()?;
    let name = name.as_internal_str();
    let here = match place {
        IgnorePlace::Folder => "/".to_owned(),
        _ if parent.is_root() => "/".to_owned(),
        _ => format!("/{}/", escaped(parent.as_internal_file_string())),
    };
    let rule = match (choice, folder) {
        (IgnoreChoice::Folder, true) => format!("{here}{}/", escaped(name)),
        // A folder's own `.gitignore` cannot ignore that folder.
        (IgnoreChoice::Folder, false) => (!parent.is_root() && place != IgnorePlace::Folder).then_some(here)?,
        (_, true) => return None,
        (IgnoreChoice::File, false) => format!("{here}{}", escaped(name)),
        (IgnoreChoice::Name, false) if name.starts_with(['#', '!']) => format!("\\{}", escaped(name)),
        (IgnoreChoice::Name, false) => escaped(name),
        (IgnoreChoice::Extension, false) => format!("*{}", escaped(extension(name)?)),
        (IgnoreChoice::DoubleExtension, false) => format!("*{}", escaped(double_extension(name)?)),
        (IgnoreChoice::ExtensionHere, false) => format!("{here}*{}", escaped(extension(name)?)),
    };
    // Readers drop trailing spaces; escaping the last one keeps them all.
    Some(match rule.strip_suffix(' ') {
        Some(start) => format!("{start}\\ "),
        None => rule,
    })
}

/// Reads `rule` alone as jj reads it from `file`, which holds for `prefix` and below.
fn reader(prefix: &RepoPath, file: &Path, rule: &str) -> Result<Arc<GitIgnoreFile>, MutateError> {
    GitIgnoreFile::empty()
        .chain(prefix, file, format!("{rule}\n").as_bytes())
        .map_err(be)
}

/// The folder whose files a rule in the file of `place` can match.
fn prefix(path: &RepoPath, place: IgnorePlace) -> &RepoPath {
    match place {
        IgnorePlace::Folder => path.parent().unwrap_or(RepoPath::root()),
        IgnorePlace::Project | IgnorePlace::InfoExclude | IgnorePlace::Global => RepoPath::root(),
    }
}

/// Whether one of the folders above `path` is ignored, and every file in it with it: the reader
/// itself looks at one path only.
fn in_matched_folder(ignores: &GitIgnoreFile, path: &RepoPath) -> bool {
    path.ancestors().skip(1).any(|folder| ignores.matches_dir(folder))
}

/// See [`crate::Repo::ignore_options`].
pub(crate) fn ignore_options(workspace: &Workspace, path: &str, folder: bool) -> Result<IgnoreOptions, MutateError> {
    let path = parse_path(workspace, path)?;
    let mut targets = targets(workspace, &path)?;
    // Only here: `write_rule` still finds the file, so it can say that it became a link.
    targets.retain(|(place, file)| !is_skipped_link(*place, file));
    let mut rules = Vec::new();
    for choice in [
        IgnoreChoice::File,
        IgnoreChoice::Name,
        IgnoreChoice::Extension,
        IgnoreChoice::DoubleExtension,
        IgnoreChoice::ExtensionHere,
        IgnoreChoice::Folder,
    ] {
        for (place, file) in &targets {
            let Some(rule) = compose(&path, folder, choice, *place) else {
                continue;
            };
            // A name no ignore file can hold (a line break, only white space) has no rule.
            let ignores = reader(prefix(&path, *place), file, &rule)?;
            let matched = if folder {
                ignores.matches_dir(&path)
            } else {
                ignores.matches_file(&path) || in_matched_folder(&ignores, &path)
            };
            if matched && check_rule(&rule).is_ok() {
                rules.push(IgnoreRule {
                    choice,
                    place: *place,
                    rule,
                });
            }
        }
    }
    Ok(IgnoreOptions {
        targets: targets
            .iter()
            .map(|(place, file)| IgnoreTarget {
                place: *place,
                path: shown_path(workspace, file),
            })
            .collect(),
        rules,
    })
}

/// See [`crate::Repo::ignore_matches`].
pub(crate) fn ignore_matches(
    workspace: &Workspace,
    path: &str,
    place: IgnorePlace,
    rule: &str,
) -> Result<Vec<IgnoreMatch>, MutateError> {
    check_rule(rule)?;
    let path = parse_path(workspace, path)?;
    let file = target(workspace, &path, place)?;
    let ignores = reader(prefix(&path, place), &file, rule)?;

    let repo = crate::snapshot::reload_head(workspace).map_err(be)?;
    let wc_id = repo
        .view()
        .get_wc_commit_id(workspace.workspace_name())
        .ok_or(MutateError::NoWorkingCopy)?;
    let wc_commit = repo.store().get_commit(wc_id).map_err(be)?;
    let mut matched = Vec::new();
    for (tracked, value) in futures::executor::block_on_stream(wc_commit.tree().entries()) {
        value.map_err(be)?;
        if ignores.matches_file(&tracked) || in_matched_folder(&ignores, &tracked) {
            matched.push(tracked);
        }
    }

    let files = FilesMatcher::new(&matched);
    let mut committed = HashSet::new();
    for parent_id in wc_commit.parent_ids() {
        let parent = repo.store().get_commit(parent_id).map_err(be)?;
        for (tracked, value) in futures::executor::block_on_stream(parent.tree().entries_matching(&files)) {
            value.map_err(be)?;
            committed.insert(tracked);
        }
    }
    Ok(matched
        .iter()
        .map(|tracked| IgnoreMatch {
            path: tracked.as_internal_file_string().to_owned(),
            committed: committed.contains(tracked),
        })
        .collect())
}

/// A rule that a call wrote, with what it takes to remove it again.
pub(crate) struct WrittenRule {
    file: PathBuf,
    shown: String,
    /// The file's length before the call; `None` when the call created the file.
    old_len: Option<u64>,
    /// The whole content the call left.
    content: Vec<u8>,
    /// The folders the call created, the innermost first.
    folders: Vec<PathBuf>,
}

impl WrittenRule {
    /// Puts the ignore file back as it was before the call, when nobody changed it since.
    ///
    /// # Errors
    ///
    /// The sentence that says why the rule still stands there.
    pub(crate) fn take_back(&self) -> Result<(), String> {
        let shown = &self.shown;
        let now = fs::read(&self.file).map_err(|e| format!("The rule may still be in {shown}: {e}"))?;
        if now != self.content {
            return Err(format!(
                "The rule stays in {shown}, because the file was changed in the meantime."
            ));
        }
        self.restore()
            .map_err(|e| format!("The rule could not be removed from {shown}: {e}"))
    }

    fn restore(&self) -> io::Result<()> {
        if let Some(old_len) = self.old_len {
            return OpenOptions::new().write(true).open(&self.file)?.set_len(old_len);
        }
        // Through a link that pointed to nothing, the call created the link's target.
        fs::remove_file(fs::canonicalize(&self.file)?)?;
        self.remove_folders();
        Ok(())
    }

    fn remove_folders(&self) {
        // A folder that got other files in the meantime is not empty, and stays.
        for folder in &self.folders {
            let _ = fs::remove_dir(folder);
        }
    }

    /// Creates the folders, then appends the last `added` bytes of the content.
    fn append(&self, added: usize) -> io::Result<()> {
        if let Some(folder) = self.file.parent() {
            fs::create_dir_all(folder)?;
        }
        // Appending never rewrites the rest of the file, and follows a link.
        let mut file = OpenOptions::new().append(true).create(true).open(&self.file)?;
        let written = file.write_all(&self.content[self.content.len() - added..]);
        if written.is_err() {
            let _ = self.restore();
        }
        written
    }
}

/// The line break of the file's last finished line, which its other lines are taken to share.
fn line_break(content: &[u8]) -> &'static [u8] {
    match content.iter().rposition(|byte| *byte == b'\n') {
        Some(end) if content[..end].ends_with(b"\r") => b"\r\n",
        _ => b"\n",
    }
}

/// Whether the sparse patterns leave out the `.gitignore` of `place`. While that file is missing on
/// disk, jj reads the one of `@`; a new file would take its place and lose all its rules.
fn outside_sparse(workspace: &Workspace, path: &RepoPath, place: IgnorePlace) -> Result<bool, MutateError> {
    if matches!(place, IgnorePlace::InfoExclude | IgnorePlace::Global) {
        return Ok(false);
    }
    let file = prefix(path, place).join(RepoPathComponent::new(".gitignore").map_err(be)?);
    let patterns = workspace.working_copy().sparse_patterns().map_err(be)?;
    Ok(!PrefixMatcher::new(patterns).matches(&file))
}

/// Appends `rule` to the ignore file of `place`, unless the file already has that line (`None`).
/// `untracks` says that the caller then stops tracking files: jj itself refuses that for a file
/// that nothing it reads ignores.
///
/// # Errors
///
/// - [`MutateError::InvalidInput`] — the rule is blank or not one line, `path` is no path in the
///   workspace, the project has no such ignore file, the file is a `.gitignore` that is a link
///   (only without `untracks`), is not checked out because of the sparse patterns, or cannot be
///   read or written; the file is as before.
/// - [`MutateError::Backend`] — the git repository could not be re-opened.
pub(crate) fn write_rule(
    workspace: &Workspace,
    path: &str,
    place: IgnorePlace,
    rule: &str,
    untracks: bool,
) -> Result<Option<WrittenRule>, MutateError> {
    check_rule(rule)?;
    let path = parse_path(workspace, path)?;
    let file = target(workspace, &path, place)?;
    let shown = shown_path(workspace, &file);
    if !untracks && is_skipped_link(place, &file) {
        return Err(MutateError::invalid(format!(
            "{shown} is a symbolic link, which jj does not read"
        )));
    }
    let old = match fs::read(&file) {
        Ok(old) => Some(old),
        Err(e) if e.kind() == io::ErrorKind::NotFound && outside_sparse(workspace, &path, place)? => {
            return Err(MutateError::invalid(format!(
                "{shown} is outside this workspace's sparse patterns"
            )));
        }
        Err(e) if e.kind() == io::ErrorKind::NotFound => None,
        Err(e) => return Err(MutateError::invalid(format!("Failed to read {shown}: {e}"))),
    };
    let old_len = old.as_ref().map(|old| old.len() as u64);
    let mut content = old.unwrap_or_default();
    if content
        .split(|byte| *byte == b'\n')
        .any(|line| line.strip_suffix(b"\r").unwrap_or(line) == rule.as_bytes())
    {
        return Ok(None);
    }
    let before = content.len();
    let line_break = line_break(&content);
    if !content.is_empty() && !content.ends_with(b"\n") {
        content.extend_from_slice(line_break);
    }
    content.extend_from_slice(rule.as_bytes());
    content.extend_from_slice(line_break);
    let added = content.len() - before;
    let written = WrittenRule {
        folders: file
            .ancestors()
            .skip(1)
            .take_while(|folder| !folder.exists())
            .map(Path::to_owned)
            .collect(),
        file,
        shown,
        old_len,
        content,
    };
    if let Err(e) = written.append(added) {
        written.remove_folders();
        return Err(MutateError::invalid(format!("Failed to write {}: {e}", written.shown)));
    }
    Ok(Some(written))
}

#[cfg(test)]
mod tests {
    use super::{ignore_matches, write_rule, IgnorePlace, MutateError};

    /// Through [`crate::Repo::ignore`] only another process could change the file between the write
    /// and the refusal, so the two steps run here by hand.
    #[test]
    fn a_rule_stays_when_the_file_was_changed_or_removed_since() {
        test_helpers::pin_test_env();
        let tmp = tempfile::TempDir::new().expect("tempdir");
        let repo = crate::Repo::init(&crate::InitOptions {
            path: tmp.path().to_owned(),
            ..Default::default()
        })
        .result
        .expect("init");
        let file = repo.workspace_root().join(".gitignore");
        std::fs::write(&file, "a\n").expect("write");
        let write = || {
            write_rule(repo.workspace(), "x.log", IgnorePlace::Project, "*.log", true)
                .expect("write")
                .expect("a new line")
        };

        let written = write();
        std::fs::write(&file, "a\n*.log\nb\n").expect("someone else");
        assert_eq!(
            written.take_back(),
            Err("The rule stays in .gitignore, because the file was changed in the meantime.".to_owned())
        );
        assert_eq!(std::fs::read_to_string(&file).expect("read"), "a\n*.log\nb\n");

        std::fs::write(&file, "a\n").expect("reset");
        let written = write();
        std::fs::remove_file(&file).expect("someone else");
        let reason = written.take_back().expect_err("nothing to read");
        assert!(reason.starts_with("The rule may still be in .gitignore: "), "{reason}");
        assert!(!file.exists(), "and it is not created again");
    }

    #[test]
    fn a_head_that_no_longer_loads_is_a_backend_error() {
        let (_tmp, repo) = crate::test_support::repo_with_a_broken_head();
        let result = ignore_matches(repo.workspace(), "a", IgnorePlace::Project, "a");
        assert!(matches!(result, Err(MutateError::Backend(_))), "{result:?}");
    }
}
