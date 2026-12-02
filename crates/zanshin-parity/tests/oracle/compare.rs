// SPDX-License-Identifier: MIT

//! Aspect-by-aspect comparison of the two repos, and what each side's call returned.

use std::collections::BTreeMap;
use std::collections::BTreeSet;

use crate::driver::CliRun;

/// The aspects a scenario adds beyond the repo state: how the call ended, the scenario's own
/// read-back (`Scenario::extra`), and the value the call returned (`Scenario::cli_value`).
pub const OUTCOME_ASPECTS: &[&str] = &["outcome", "warnings", "extra", "value"];

/// How one side's call ended. Refusal and warnings are compared as facts, not texts: the CLI's
/// are terminal text, Zanshin's are typed (Story 9.47 compares only refused/warned).
pub struct Outcome {
    pub refused: bool,
    pub warnings: usize,
    /// What the call returned, rendered as the CLI prints it; compared only in a scenario with a
    /// `Scenario::cli_value`.
    pub value: Option<String>,
}

/// A `zanshin-jj` verb's result plus the warnings it left on the handle.
pub fn zanshin_outcome<T, E>(repo: &mut zanshin_jj::Repo, result: &Result<T, E>) -> Outcome {
    Outcome {
        refused: result.is_err(),
        warnings: repo.take_warnings().len(),
        value: None,
    }
}

/// `zanshin_jj::config_set`'s outcome (a free function: it carries its warnings itself).
pub fn config_outcome(outcome: &zanshin_jj::ConfigSetOutcome) -> Outcome {
    Outcome {
        refused: outcome.result.is_err(),
        warnings: outcome.warnings.len(),
        value: None,
    }
}

/// `Repo::init`'s outcome.
pub fn init_outcome(outcome: &zanshin_jj::CreationOutcome) -> Outcome {
    Outcome {
        refused: outcome.result.is_err(),
        warnings: outcome.warnings.len(),
        value: None,
    }
}

/// The CLI's outcome: a failed exit is a refusal; each `Warning: ` line on stderr is a warning.
pub fn cli_outcome(run: &CliRun) -> Outcome {
    Outcome {
        refused: !run.success,
        warnings: run.stderr.lines().filter(|line| line.starts_with("Warning: ")).count(),
        value: None,
    }
}

/// `outcome` (`ok` / `refused`) and `warnings` (a count) as aspects.
pub fn outcome_aspects(outcome: &Outcome) -> BTreeMap<&'static str, String> {
    BTreeMap::from([
        ("outcome", if outcome.refused { "refused" } else { "ok" }.to_owned()),
        ("warnings", outcome.warnings.to_string()),
    ])
}

/// What a scenario's call does on both sides: refuse, succeed and write an operation that is not
/// a snapshot, or succeed and write none (read verbs included). A creation is `Refused` or `Done`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Expect {
    Done,
    NoOp,
    Refused,
}

impl Expect {
    /// What one side did: whether its call refused, and whether it wrote an operation that is
    /// not a snapshot.
    pub fn observed(refused: bool, wrote_non_snapshot: bool) -> Self {
        match (refused, wrote_non_snapshot) {
            (true, _) => Self::Refused,
            (false, true) => Self::Done,
            (false, false) => Self::NoOp,
        }
    }

    /// What one side of a creation did: a creation that does not refuse always writes.
    pub fn observed_creation(refused: bool) -> Self {
        Self::observed(refused, true)
    }
}

/// The problem when both sides agree on an outcome other than `expected`. When they disagree the
/// `outcome` / `ops written` divergence (or its ledger entry) reports it, so this stays silent.
pub fn expectation_problem(expected: Expect, zanshin: Expect, cli: Expect) -> Option<String> {
    (zanshin == cli && zanshin != expected)
        .then(|| format!("both sides {zanshin:?}, the scenario expects {expected:?}"))
}

/// One aspect where Zanshin's repo (A) and the CLI's repo (B) differ.
pub struct Divergence {
    pub aspect: String,
    pub zanshin: String,
    pub cli: String,
}

/// Every aspect whose value differs between `a` (Zanshin) and `b` (CLI), a missing key included.
pub fn compare(a: &BTreeMap<&'static str, String>, b: &BTreeMap<&'static str, String>) -> Vec<Divergence> {
    let keys: BTreeSet<&&str> = a.keys().chain(b.keys()).collect();
    keys.into_iter()
        .filter(|key| a.get(**key) != b.get(**key))
        .map(|key| Divergence {
            aspect: (*key).to_owned(),
            zanshin: a.get(*key).cloned().unwrap_or_default(),
            cli: b.get(*key).cloned().unwrap_or_default(),
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::expectation_problem;
    use super::Expect;

    #[test]
    fn both_sides_on_another_outcome_than_expected_is_a_problem() {
        assert_eq!(
            expectation_problem(Expect::Refused, Expect::Done, Expect::Done).as_deref(),
            Some("both sides Done, the scenario expects Refused")
        );
    }

    #[test]
    fn sides_that_disagree_leave_the_report_to_the_divergences() {
        assert_eq!(
            expectation_problem(Expect::Refused, Expect::Refused, Expect::Done),
            None
        );
    }

    #[test]
    fn both_sides_on_the_expected_outcome_is_no_problem() {
        assert_eq!(expectation_problem(Expect::NoOp, Expect::NoOp, Expect::NoOp), None);
    }

    #[test]
    fn a_side_that_wrote_a_non_snapshot_operation_is_done() {
        assert_eq!(Expect::observed(false, true), Expect::Done);
        assert_eq!(Expect::observed(false, false), Expect::NoOp);
        assert_eq!(Expect::observed(true, true), Expect::Refused);
    }

    #[test]
    fn a_creation_is_refused_or_done() {
        assert_eq!(Expect::observed_creation(true), Expect::Refused);
        assert_eq!(Expect::observed_creation(false), Expect::Done);
    }
}
