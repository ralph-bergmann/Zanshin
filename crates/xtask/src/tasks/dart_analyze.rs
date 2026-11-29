// SPDX-License-Identifier: MIT

//! `dart-analyze` — the gate's `dart analyze` for one package, failing on every finding.
//!
//! The task runs `dart analyze --plugins --format=machine` in the current directory (the package) and
//! fails on any finding, whatever its severity.
//!
//! `--plugins` runs the analyzer plugins as on CI. Without it, `dart analyze` skips plugins whose
//! configuration changed until someone trusts them and still reports no issues, so the task also fails
//! when the output says that plugins were skipped.

use std::process::Command;

type DynError = Box<dyn std::error::Error + Send + Sync + 'static>;

/// Part of the notice `dart analyze` prints when it skipped untrusted plugins.
const UNTRUSTED_PLUGINS: &str = "--trust-plugins";

/// One line of `dart analyze --format=machine`: `SEVERITY|TYPE|CODE|FILE|LINE|COLUMN|LENGTH|MESSAGE`.
#[derive(Debug, PartialEq, Eq)]
struct Finding {
    severity: String,
    code: String,
    file: String,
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
            severity: severity.to_lowercase(),
            code: code.to_lowercase(),
            file: (*file).to_owned(),
            line: row.parse().ok()?,
            column: column.parse().ok()?,
            message: message.replace("\\|", "|"),
        })
    }
}

/// Run `xtask dart-analyze`: fail on every finding.
///
/// # Errors
/// Fails when a finding exists, when `dart analyze` skipped its plugins or when it failed without
/// findings.
pub fn run() -> Result<(), DynError> {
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
    let prefix = format!("{}/", dir.display());
    for finding in &findings {
        println!(
            "  {} - {}:{}:{} - {} - {}",
            finding.severity,
            finding.file.strip_prefix(&prefix).unwrap_or(&finding.file),
            finding.line,
            finding.column,
            finding.message,
            finding.code
        );
    }
    println!("dart analyze: {} findings.", findings.len());
    if findings.is_empty() {
        Ok(())
    } else {
        Err(format!("{} findings", findings.len()).into())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_a_machine_line_and_skips_other_output() {
        let line = "WARNING|STATIC_WARNING|MEMBER_ORDERING|/r/a.dart|12|3|5|Put \\| first";
        assert_eq!(
            Finding::parse(line),
            Some(Finding {
                severity: "warning".to_owned(),
                code: "member_ordering".to_owned(),
                file: "/r/a.dart".to_owned(),
                line: 12,
                column: 3,
                message: "Put | first".to_owned(),
            })
        );
        assert_eq!(Finding::parse("Analyzing app..."), None);
        assert_eq!(Finding::parse("A|B|C|/r/a.dart|x|1|1|m"), None);
    }
}
