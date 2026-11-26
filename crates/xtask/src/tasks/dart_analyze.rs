// SPDX-License-Identifier: MIT

//! `dart-analyze` — the gate's `dart analyze` for one package, failing only on new and changed code.
//!
//! The lint rules hold for code written or changed after `--since` (Ralph, 2026-11-26); older code may
//! keep its findings. The task runs `dart analyze --plugins --format=machine` in the current directory
//! (the package), asks `git blame` which commit last changed each finding's line, and fails on a
//! finding whose line came after `--since`: a commit `--since` cannot reach, an uncommitted change or
//! an untracked file. A finding in an older line is only counted. An error always fails, whatever its
//! age, because it breaks the build.
//!
//! `--plugins` runs the analyzer plugins as on CI. Without it, `dart analyze` skips plugins whose
//! configuration changed until someone trusts them and still reports no issues, so the task also fails
//! when the output says that plugins were skipped.

use std::collections::{BTreeMap, HashSet};
use std::path::{Path, PathBuf};
use std::process::Command;

use super::gate_plan::git;

type DynError = Box<dyn std::error::Error + Send + Sync + 'static>;

/// Part of the notice `dart analyze` prints when it skipped untrusted plugins.
const UNTRUSTED_PLUGINS: &str = "--trust-plugins";

/// What `git blame` names a line that is not committed yet.
const NOT_COMMITTED: &str = "0000000000000000000000000000000000000000";

#[derive(clap::Args)]
pub struct DartAnalyzeArgs {
    /// The newest commit whose code is exempt: a finding in a line that this commit or one of its
    /// ancestors last changed does not fail.
    #[arg(long)]
    since: String,
}

/// One line of `dart analyze --format=machine`: `SEVERITY|TYPE|CODE|FILE|LINE|COLUMN|LENGTH|MESSAGE`.
#[derive(Debug, PartialEq, Eq)]
struct Finding {
    severity: String,
    code: String,
    file: PathBuf,
    line: usize,
    column: usize,
    message: String,
}

impl Finding {
    /// The finding on `line`, or `None` for any other output line.
    fn parse(line: &str) -> Option<Self> {
        let fields: Vec<&str> = line.splitn(8, '|').collect();
        let [severity, _, code, file, row, column, _, message] = fields.as_slice() else {
            return None;
        };
        Some(Self {
            severity: (*severity).to_owned(),
            code: code.to_lowercase(),
            file: PathBuf::from(file),
            line: row.parse().ok()?,
            column: column.parse().ok()?,
            message: message.replace("\\|", "|"),
        })
    }
}

/// Run `xtask dart-analyze`: fail on every finding in new or changed code, count the others.
///
/// # Errors
/// Fails when such a finding exists, when `dart analyze` skipped its plugins or failed without
/// findings, or when git cannot answer.
pub fn run(args: &DartAnalyzeArgs) -> Result<(), DynError> {
    let dir = std::env::current_dir()?;
    let output = Command::new("dart")
        .args(["analyze", "--plugins", "--format=machine"])
        .current_dir(&dir)
        .output()
        .map_err(|e| format!("running dart analyze: {e}"))?;
    let text = format!(
        "{}{}",
        String::from_utf8_lossy(&output.stdout),
        String::from_utf8_lossy(&output.stderr)
    );
    if text.contains(UNTRUSTED_PLUGINS) {
        return Err(format!("dart analyze skipped the analyzer plugins:\n{text}").into());
    }
    let findings: Vec<Finding> = text.lines().filter_map(Finding::parse).collect();
    if findings.is_empty() && !output.status.success() {
        return Err(format!("dart analyze failed without findings:\n{text}").into());
    }
    let fresh: HashSet<String> = git(&dir, None, &["rev-list", &format!("{}..HEAD", args.since)])?
        .lines()
        .map(str::to_owned)
        .collect();
    let (new, old) = split(findings, |file| blame(&dir, file), &fresh)?;
    for finding in &new {
        let file = finding.file.strip_prefix(&dir).unwrap_or(&finding.file);
        println!(
            "  {} - {}:{}:{} - {} - {}",
            finding.severity.to_lowercase(),
            file.display(),
            finding.line,
            finding.column,
            finding.message,
            finding.code
        );
    }
    let since: String = args.since.chars().take(8).collect();
    println!(
        "dart analyze: {} findings in code changed after {since}, {old} in older code (not counted).",
        new.len()
    );
    if new.is_empty() {
        Ok(())
    } else {
        Err(format!("{} findings in new or changed code", new.len()).into())
    }
}

/// The findings that fail and the number of those that do not. `blame` maps a file to the commit
/// that last changed each line, or `None` for an untracked file; `fresh` holds the commits after
/// `--since`.
fn split(
    findings: Vec<Finding>,
    mut blame: impl FnMut(&Path) -> Result<Option<BTreeMap<usize, String>>, DynError>,
    fresh: &HashSet<String>,
) -> Result<(Vec<Finding>, usize), DynError> {
    let mut blames: BTreeMap<PathBuf, Option<BTreeMap<usize, String>>> = BTreeMap::new();
    let mut new = Vec::new();
    let mut old = 0;
    for finding in findings {
        if !blames.contains_key(&finding.file) {
            let lines = blame(&finding.file)?;
            blames.insert(finding.file.clone(), lines);
        }
        let commit = blames[&finding.file]
            .as_ref()
            .and_then(|lines| lines.get(&finding.line));
        let is_new = finding.severity == "ERROR"
            || commit.is_none_or(|commit| commit == NOT_COMMITTED || fresh.contains(commit));
        if is_new {
            new.push(finding);
        } else {
            old += 1;
        }
    }
    Ok((new, old))
}

/// The commit that last changed each line of `file` in the working tree, whitespace ignored; `None`
/// when git does not track the file.
fn blame(dir: &Path, file: &Path) -> Result<Option<BTreeMap<usize, String>>, DynError> {
    let path = file.to_string_lossy();
    if git(dir, None, &["ls-files", "--", &path])?.trim().is_empty() {
        return Ok(None);
    }
    Ok(Some(parse_blame(&git(
        dir,
        None,
        &["blame", "--line-porcelain", "-w", "--", &path],
    )?)))
}

/// Line number → commit from `git blame --line-porcelain`: each line's block starts with
/// `<commit> <original line> <final line> [<group size>]` and ends with the line's text after a tab.
fn parse_blame(porcelain: &str) -> BTreeMap<usize, String> {
    porcelain
        .lines()
        .filter(|line| !line.starts_with('\t'))
        .filter_map(|line| {
            let mut words = line.split(' ');
            let commit = words.next()?;
            if commit.len() != 40 || !commit.bytes().all(|b| b.is_ascii_hexdigit()) {
                return None;
            }
            let final_line = words.nth(1)?.parse().ok()?;
            Some((final_line, commit.to_owned()))
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;

    const OLD: &str = "1111111111111111111111111111111111111111";
    const NEW: &str = "2222222222222222222222222222222222222222";

    fn finding(severity: &str, file: &str, line: usize) -> Finding {
        Finding {
            severity: severity.to_owned(),
            code: "member_ordering".to_owned(),
            file: PathBuf::from(file),
            line,
            column: 1,
            message: "m".to_owned(),
        }
    }

    #[test]
    fn parses_a_machine_line_and_skips_other_output() {
        let line = "WARNING|STATIC_WARNING|MEMBER_ORDERING|/r/a.dart|12|3|5|Put \\| first";
        assert_eq!(
            Finding::parse(line),
            Some(Finding {
                severity: "WARNING".to_owned(),
                code: "member_ordering".to_owned(),
                file: PathBuf::from("/r/a.dart"),
                line: 12,
                column: 3,
                message: "Put | first".to_owned(),
            })
        );
        assert_eq!(Finding::parse("Analyzing app..."), None);
        assert_eq!(Finding::parse("A|B|C|/r/a.dart|x|1|1|m"), None);
    }

    #[test]
    fn parses_line_porcelain_by_final_line() {
        let porcelain = format!(
            "{OLD} 1 1 2\nauthor A\nboundary\n\tfirst\n{OLD} 2 2\nauthor A\n\tsecond\n{NEW} 5 3 1\nauthor B\n\t{OLD} 9 9\n"
        );
        let lines = parse_blame(&porcelain);
        assert_eq!(lines.len(), 3, "{lines:?}");
        assert_eq!(lines[&1], OLD);
        assert_eq!(lines[&2], OLD);
        assert_eq!(lines[&3], NEW);
    }

    #[test]
    fn fails_new_uncommitted_untracked_and_errors_only() {
        let fresh: HashSet<String> = [NEW.to_owned()].into();
        let findings = vec![
            finding("WARNING", "/r/a.dart", 1),
            finding("WARNING", "/r/a.dart", 2),
            finding("INFO", "/r/a.dart", 3),
            finding("ERROR", "/r/a.dart", 1),
            finding("WARNING", "/r/untracked.dart", 1),
            finding("WARNING", "/r/a.dart", 99),
        ];
        let mut asked = Vec::new();
        let (new, old) = split(
            findings,
            |file| {
                asked.push(file.to_path_buf());
                Ok((file == Path::new("/r/a.dart"))
                    .then(|| BTreeMap::from([(1, OLD.to_owned()), (2, NEW.to_owned()), (3, NOT_COMMITTED.to_owned())])))
            },
            &fresh,
        )
        .unwrap();
        assert_eq!(old, 1);
        let lines: Vec<(&str, usize)> = new.iter().map(|f| (f.severity.as_str(), f.line)).collect();
        assert_eq!(
            lines,
            [
                ("WARNING", 2),
                ("INFO", 3),
                ("ERROR", 1),
                ("WARNING", 1),
                ("WARNING", 99)
            ]
        );
        assert_eq!(asked.len(), 2, "each file is blamed once");
    }

    #[test]
    fn blames_a_real_repository() {
        let repo = tempfile::tempdir().unwrap();
        let root = repo.path();
        let run = |args: &[&str]| git(root, None, args).unwrap();
        run(&["init", "-q"]);
        run(&["config", "user.email", "t@t"]);
        run(&["config", "user.name", "t"]);
        let tracked = root.join("a.dart");
        fs::write(&tracked, "one\ntwo\n").unwrap();
        run(&["add", "a.dart"]);
        // A global commit.gpgsign would make the commit ask for a key.
        run(&["-c", "commit.gpgsign=false", "commit", "-q", "-m", "first"]);
        let first = run(&["rev-parse", "HEAD"]).trim().to_owned();
        fs::write(&tracked, "one\n  two\nthree\n").unwrap();

        let lines = blame(root, &tracked).unwrap().unwrap();
        assert_eq!(lines[&1], first);
        assert_eq!(lines[&2], first, "a whitespace change keeps the line's commit");
        assert_eq!(lines[&3], NOT_COMMITTED);

        let untracked = root.join("b.dart");
        fs::write(&untracked, "x\n").unwrap();
        assert_eq!(blame(root, &untracked).unwrap(), None);
    }
}
