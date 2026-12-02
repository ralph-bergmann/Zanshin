// SPDX-License-Identifier: MIT

//! `coverage-check` — per-file Rust coverage **ratchet** gate.
//!
//! Reads the unified LCOV tracefile (the union of the FFI-path coverage and the
//! cargo-test coverage — see [`super::lcov_union`] and `Makefile.toml
//! [tasks.coverage]`), computes per-file line coverage, and gates it against a
//! committed baseline:
//!
//!   * a tracked file's coverage may not DROP (beyond `epsilon_pct`) — regression;
//!   * a NEW file must meet `new_file_floor_pct` — so no untested code slips in;
//!   * when coverage RISES (beyond `epsilon_pct`) the baseline is raised in place
//!     (the ratchet only ever tightens) and must be committed alongside the change;
//!   * a run that drops a baseline entry and adds a new file fails unless the
//!     baseline acknowledges the drop: `renamed <old> <new>` (the new path must
//!     reach the old value) or `removed <old>` (the new path needs the floor);
//!   * every `extern "C" fn` in `zanshin-ffi` outside [`EXTERN_COV_ALLOW`] needs a
//!     positive `FNDA` line (see [`uncovered_externs`]).
//!
//! Scope: only workspace source under `crates/` is considered. Non-workspace
//! paths (stdlib under `.rustup`, the cargo registry) are dropped by the
//! `--workspace-root` relativisation, and `exclude_prefix` entries (xtask,
//! test-helpers) are filtered out. **Coverage here is Rust-only** — the union is
//! built from the cdylib (FFI path) and the cargo test binaries; Dart-side lines
//! are not measured by this gate.
//!
//! The baseline format is a small hand-rolled text file (no serde dependency, in
//! keeping with [`super::lcov_union`]'s hand-rolled LCOV parsing). It carries a
//! config header (`epsilon_pct`, `new_file_floor_pct`, `exclude_prefix`) followed
//! by one `path = pct` line per tracked file. The first run (baseline missing)
//! seeds it from the current measurement without enforcing the floor — the
//! ratchet tightens from "wherever we are today" upward.
//!
//! Note (Rule of Three): this is the second consumer of LCOV parsing after
//! `lcov_union.rs`, but the two parse different subsets (this one needs only
//! `SF`/`DA`), so the parsing is kept local rather than prematurely extracted
//! into a shared module — revisit if a third consumer appears.

use std::collections::{BTreeMap, BTreeSet};
use std::fmt::Write as _;
use std::fs;
use std::path::{Path, PathBuf};

type DynError = Box<dyn std::error::Error + Send + Sync + 'static>;

/// Default tolerance (percentage points) absorbing measurement jitter: a change
/// within ±epsilon neither fails the gate nor churns the baseline.
const DEFAULT_EPSILON_PCT: f64 = 0.10;
/// Default minimum line coverage a brand-new file must reach.
const DEFAULT_NEW_FILE_FLOOR_PCT: f64 = 80.0;
/// Default exclusions (build tooling + test-only helper crate): not product code.
const DEFAULT_EXCLUDE_PREFIXES: &[&str] = &["crates/xtask/", "crates/test-helpers/"];

#[derive(clap::Args)]
pub struct CoverageCheckArgs {
    /// Unified LCOV tracefile to gate on (the `lcov-union` output).
    lcov: PathBuf,
    /// Baseline file. Created (seeded) on the first run if it does not exist.
    #[arg(short, long)]
    baseline: PathBuf,
    /// Workspace root. Absolute `SF:` paths under it are normalised to
    /// repo-relative; paths outside it (stdlib, registry) are dropped from scope.
    #[arg(long)]
    workspace_root: PathBuf,
}

/// `extern "C"` fns of `zanshin-ffi` the extern guard skips: conscious, reviewed exceptions, like an
/// `exclude_prefix`.
///
/// `zanshin_buffer_free` is the sync buffer-free: the live Dart bridge frees via the
/// `NativeFinalizer` token path (`zanshin_buffer_free_token`), so no PRODUCTION Dart code calls this
/// variant. It does have a real cdylib caller (`packages/zanshin_core/test/ffi/buffer_free_test.dart`)
/// plus the Rust cargo test `envelope_buffer_ffi_roundtrip`, so it is covered; the name stays
/// allow-listed as a deliberate exception because no production Dart path exercises it.
///
/// `recording_callback` is a test-only callback in `events.rs`'s `#[cfg(test)]` module. It is not
/// `#[no_mangle]`, so lcov names it by its mangled symbol and no plain-name `FNDA` line can exist;
/// the cargo tests that pass it to the dispatcher cover it.
const EXTERN_COV_ALLOW: &[&str] = &["zanshin_buffer_free", "recording_callback"];

/// Where the guarded `extern "C"` fns live, relative to the workspace root.
const FFI_SRC: &str = "crates/zanshin-ffi/src";

/// Lines naming a baseline entry that is gone on purpose, so the ratchet tells a rename from a new
/// untested file. They are read once and never rendered back.
#[derive(Debug, Default)]
struct Acks {
    /// `renamed <old> <new>`: new path → old path, whose value the new path inherits.
    renamed: BTreeMap<String, String>,
    /// `removed <old>`: the entry is dropped; a new file needs the floor.
    removed: BTreeSet<String>,
}

impl Acks {
    fn is_empty(&self) -> bool {
        self.renamed.is_empty() && self.removed.is_empty()
    }
}

/// The committed ratchet baseline: config knobs plus per-file coverage floors.
struct Baseline {
    epsilon_pct: f64,
    new_file_floor_pct: f64,
    exclude_prefixes: Vec<String>,
    /// `repo-relative path` → line coverage percentage (rounded to 2 decimals).
    files: BTreeMap<String, f64>,
    acks: Acks,
}

impl Baseline {
    /// Parse a baseline file. Config keys are reserved names; every other
    /// `key = value` line is a `path = pct` entry (paths contain `/`, so they
    /// never collide with the config keys). A line without `=` is an ack:
    /// `renamed <old> <new>` or `removed <old>`. Blank lines and `#` comments skipped.
    fn parse(text: &str) -> Result<Self, DynError> {
        let mut b = Baseline {
            epsilon_pct: DEFAULT_EPSILON_PCT,
            new_file_floor_pct: DEFAULT_NEW_FILE_FLOOR_PCT,
            exclude_prefixes: Vec::new(),
            files: BTreeMap::new(),
            acks: Acks::default(),
        };
        for raw in text.lines() {
            let line = raw.trim();
            if line.is_empty() || line.starts_with('#') {
                continue;
            }
            let Some((key, value)) = line.split_once('=') else {
                match line.split_whitespace().collect::<Vec<_>>()[..] {
                    ["renamed", old, new] => {
                        b.acks.renamed.insert(new.to_owned(), old.to_owned());
                    }
                    ["removed", old] => {
                        b.acks.removed.insert(old.to_owned());
                    }
                    _ => {
                        return Err(format!(
                            "malformed baseline line (no `=`, not `renamed <old> <new>` or `removed <old>`): {raw}"
                        )
                        .into());
                    }
                }
                continue;
            };
            let (key, value) = (key.trim(), value.trim());
            match key {
                "epsilon_pct" => {
                    b.epsilon_pct = value.parse().map_err(|e| format!("epsilon_pct: {value:?}: {e}"))?;
                }
                "new_file_floor_pct" => {
                    b.new_file_floor_pct = value
                        .parse()
                        .map_err(|e| format!("new_file_floor_pct: {value:?}: {e}"))?;
                }
                "exclude_prefix" => b.exclude_prefixes.push(value.to_owned()),
                path => {
                    let pct = value
                        .parse()
                        .map_err(|e| format!("coverage for {path:?}: {value:?}: {e}"))?;
                    b.files.insert(path.to_owned(), pct);
                }
            }
        }
        if b.exclude_prefixes.is_empty() {
            b.exclude_prefixes = DEFAULT_EXCLUDE_PREFIXES.iter().map(|s| (*s).to_owned()).collect();
        }
        Ok(b)
    }

    /// Render the baseline back to its committed text form (deterministic order).
    fn render(&self) -> String {
        let mut out = String::new();
        out.push_str(
            "# Zanshin Rust coverage ratchet baseline.\n\
             #\n\
             # Per-file line coverage (percent). AUTO-RAISED by `cargo make coverage`; never\n\
             # lowered. When a run raises a value, this file changes — commit it with the code\n\
             # that earned the coverage. A drop beyond epsilon_pct fails the gate; add tests.\n\
             # Rust-only (cdylib FFI path + cargo tests, unioned). See docs/coverage.md.\n\
             #\n",
        );
        let _ = writeln!(out, "epsilon_pct = {:.2}", self.epsilon_pct);
        let _ = writeln!(out, "new_file_floor_pct = {:.2}", self.new_file_floor_pct);
        for p in &self.exclude_prefixes {
            let _ = writeln!(out, "exclude_prefix = {p}");
        }
        out.push_str("#\n# path = pct\n");
        for (path, pct) in &self.files {
            let _ = writeln!(out, "{path} = {pct:.2}");
        }
        out
    }
}

/// Round to 2 decimals so storage, comparison, and rendering all agree.
fn round2(x: f64) -> f64 {
    (x * 100.0).round() / 100.0
}

/// Line coverage percentage for a `(covered, total)` pair, or `None` when the
/// file has no instrumentable lines (nothing to ratchet).
fn pct(covered: u64, total: u64) -> Option<f64> {
    if total == 0 {
        return None;
    }
    // WHY (clippy::cast_precision_loss): coverage line counts are tiny (far below
    // 2^53), so the u64→f64 cast is exact; precision loss is impossible here.
    #[allow(clippy::cast_precision_loss)]
    Some(round2(100.0 * covered as f64 / total as f64))
}

/// Parse an LCOV tracefile into per-file `(covered, total)` line counts, keeping
/// only in-scope workspace files: `SF:` paths under `root` are relativised, then
/// anything outside `crates/` or matching an exclude prefix is dropped.
fn parse_lcov_scoped(text: &str, root: &str, exclude_prefixes: &[String]) -> BTreeMap<String, (u64, u64)> {
    let mut files: BTreeMap<String, (u64, u64)> = BTreeMap::new();
    let mut current: Option<String> = None;
    for line in text.lines() {
        if let Some(sf) = line.strip_prefix("SF:") {
            current = relativise(sf, root).filter(|rel| in_scope(rel, exclude_prefixes));
            if let Some(rel) = &current {
                files.entry(rel.clone()).or_default();
            }
        } else if line == "end_of_record" {
            current = None;
        } else if let (Some(rel), Some(rest)) = (current.as_deref(), line.strip_prefix("DA:")) {
            // DA:<line>,<count>[,<checksum>] — total counts every instrumented line,
            // covered counts those with a non-zero hit count.
            if let Some((_, count)) = rest.split_once(',') {
                let count = count.split(',').next().unwrap_or("0");
                if let Ok(c) = count.parse::<u64>() {
                    let e = files.get_mut(rel).expect("SF entry precedes its DA records");
                    e.1 += 1;
                    if c > 0 {
                        e.0 += 1;
                    }
                }
            }
        }
    }
    files
}

/// Strip the `root/` prefix from an absolute `SF:` path, yielding a repo-relative
/// path. Returns `None` for paths outside the workspace (stdlib, registry).
fn relativise(sf: &str, root: &str) -> Option<String> {
    sf.strip_prefix(root)
        .map(|rest| rest.trim_start_matches('/').to_owned())
        .filter(|rel| !rel.is_empty())
}

/// A relativised path is in scope when it lives under `crates/` and matches no
/// exclude prefix.
fn in_scope(rel: &str, exclude_prefixes: &[String]) -> bool {
    rel.starts_with("crates/") && !exclude_prefixes.iter().any(|p| rel.starts_with(p.as_str()))
}

/// The outcome of comparing the current measurement against the baseline.
struct Evaluation {
    /// `(path, baseline_pct, current_pct)` — coverage dropped beyond epsilon.
    regressions: Vec<(String, f64, f64)>,
    /// `(path, current_pct, floor_pct)` — a new file below the floor.
    below_floor: Vec<(String, f64, f64)>,
    /// `(path, previous_pct_or_none, current_pct)` — a raised or newly added file.
    raised: Vec<(String, Option<f64>, f64)>,
    /// Files present in the baseline but absent from the current measurement.
    removed: Vec<String>,
    /// `(dropped, new)` when baseline entries without an ack vanished while new files appeared: a
    /// rename would otherwise let a file fall back to the floor.
    unacked: Option<(Vec<String>, Vec<String>)>,
    /// Ack lines that match nothing: `old` is no dropped baseline entry, or a `renamed` `new` is not
    /// measured. Accepting them would let a typo ack a drop and then vanish with the rewrite.
    stale_acks: Vec<String>,
    /// The baseline to write when the gate passes (existing raised, new added,
    /// removed dropped, stable kept at the old value to avoid jitter churn).
    next_files: BTreeMap<String, f64>,
}

impl Evaluation {
    fn passed(&self) -> bool {
        self.regressions.is_empty()
            && self.below_floor.is_empty()
            && self.unacked.is_none()
            && self.stale_acks.is_empty()
    }

    fn baseline_changed(&self, previous: &BTreeMap<String, f64>) -> bool {
        &self.next_files != previous
    }
}

/// Compare current per-file coverage against the baseline floors. A new path that
/// `acks` names as renamed from a baseline entry is checked against that entry.
fn evaluate(
    current: &BTreeMap<String, (u64, u64)>,
    epsilon: f64,
    floor: f64,
    baseline: &BTreeMap<String, f64>,
    acks: &Acks,
) -> Evaluation {
    let mut ev = Evaluation {
        regressions: Vec::new(),
        below_floor: Vec::new(),
        raised: Vec::new(),
        removed: Vec::new(),
        unacked: None,
        stale_acks: Vec::new(),
        next_files: BTreeMap::new(),
    };
    let mut new_paths = Vec::new();
    for (path, &(covered, total)) in current {
        let Some(cur) = pct(covered, total) else { continue };
        let tracked = baseline
            .get(path)
            .or_else(|| acks.renamed.get(path).and_then(|old| baseline.get(old)));
        if let Some(&base) = tracked {
            if cur < base - epsilon {
                ev.regressions.push((path.clone(), base, cur));
                ev.next_files.insert(path.clone(), base); // keep floor; gate fails anyway
            } else if cur > base + epsilon {
                ev.raised.push((path.clone(), Some(base), cur));
                ev.next_files.insert(path.clone(), cur);
            } else {
                ev.next_files.insert(path.clone(), base); // stable: no jitter churn
            }
        } else {
            new_paths.push(path.clone());
            if cur + epsilon < floor {
                ev.below_floor.push((path.clone(), cur, floor));
                ev.next_files.insert(path.clone(), cur);
            } else {
                ev.raised.push((path.clone(), None, cur));
                ev.next_files.insert(path.clone(), cur);
            }
        }
    }
    for path in baseline.keys() {
        if !current.contains_key(path) {
            ev.removed.push(path.clone());
        }
    }
    let unacked_dropped: Vec<String> = ev
        .removed
        .iter()
        .filter(|path| !acks.removed.contains(*path) && !acks.renamed.values().any(|old| old == *path))
        .cloned()
        .collect();
    if !unacked_dropped.is_empty() && !new_paths.is_empty() {
        ev.unacked = Some((unacked_dropped, new_paths));
    }
    let dropped = |old: &String| baseline.contains_key(old) && !current.contains_key(old);
    for (new, old) in &acks.renamed {
        if !dropped(old) || !current.contains_key(new) {
            ev.stale_acks.push(format!("renamed {old} {new}"));
        }
    }
    for old in &acks.removed {
        if !dropped(old) {
            ev.stale_acks.push(format!("removed {old}"));
        }
    }
    ev
}

/// The names of the `extern "C" fn`s in the `.rs` files under `dir`, as the pattern
/// `extern "C" fn [a-z0-9_]+` finds them (a fn-pointer type, `extern "C" fn(`, does not match).
fn extern_fns(dir: &Path) -> Result<BTreeSet<String>, DynError> {
    let mut names = BTreeSet::new();
    for entry in fs::read_dir(dir).map_err(|e| format!("reading {}: {e}", dir.display()))? {
        let path = entry?.path();
        if path.is_dir() {
            names.extend(extern_fns(&path)?);
        } else if path.extension().is_some_and(|ext| ext == "rs") {
            let text = fs::read_to_string(&path).map_err(|e| format!("reading {}: {e}", path.display()))?;
            for (start, marker) in text.match_indices("extern \"C\" fn ") {
                let rest = &text[start + marker.len()..];
                let end = rest
                    .find(|c: char| !(c.is_ascii_lowercase() || c.is_ascii_digit() || c == '_'))
                    .unwrap_or(rest.len());
                if end > 0 {
                    names.insert(rest[..end].to_owned());
                }
            }
        }
    }
    Ok(names)
}

/// The `names` outside [`EXTERN_COV_ALLOW`] without an `FNDA:<n>,<name>` line with n > 0 in `lcov`.
///
/// A `#[no_mangle]` extern fn is not credited by cargo-llvm-cov (release cdylib vs debug cargo
/// function hashes), so its only coverage source is a `packages/zanshin_core` test calling it
/// through the cdylib. Without this guard an uncovered extern fn stays invisible while its file's
/// floor is below 100%, and a transient cargo attribution can let the ratchet auto-raise that floor
/// and freeze a non-reproducible high. `FNDA` lines are unique per `#[no_mangle]` name and
/// max-merged by the union; a `DA` line number would repeat across files.
fn uncovered_externs(names: &BTreeSet<String>, lcov: &str) -> Vec<String> {
    let covered: BTreeSet<&str> = lcov
        .lines()
        .filter_map(|line| line.strip_prefix("FNDA:")?.split_once(','))
        .filter(|(count, _)| count.parse::<u64>().is_ok_and(|count| count > 0))
        .map(|(_, name)| name)
        .collect();
    names
        .iter()
        .filter(|name| !EXTERN_COV_ALLOW.contains(&name.as_str()) && !covered.contains(name.as_str()))
        .cloned()
        .collect()
}

/// Aggregate covered/total across all in-scope files, for the overall summary.
fn overall(current: &BTreeMap<String, (u64, u64)>) -> (u64, u64) {
    current.values().fold((0, 0), |(c, t), &(fc, ft)| (c + fc, t + ft))
}

/// Run `xtask coverage-check`: parse the unified LCOV, gate it against the
/// baseline, raise the baseline on improvement, and exit non-zero on regression.
///
/// # Errors
/// Returns an error if the LCOV or baseline cannot be read/parsed, or the
/// baseline cannot be written. A coverage regression is reported via
/// [`std::process::exit`] (exit code 1), not an `Err`.
pub fn run(args: &CoverageCheckArgs) -> Result<(), DynError> {
    let lcov_text = fs::read_to_string(&args.lcov).map_err(|e| format!("reading {}: {e}", args.lcov.display()))?;
    let root = args.workspace_root.to_string_lossy().trim_end_matches('/').to_owned();

    // Before any baseline write, so a red guard never leaves a raised baseline behind.
    let uncovered = uncovered_externs(&extern_fns(&args.workspace_root.join(FFI_SRC))?, &lcov_text);
    if !uncovered.is_empty() {
        eprintln!(
            "extern-coverage: FAIL — uncovered extern \"C\" fn(s) in zanshin-ffi: {}",
            uncovered.join(" ")
        );
        eprintln!("  cargo-llvm-cov does not credit #[no_mangle] extern fns; add a packages/zanshin_core");
        eprintln!("  test that calls each through the cdylib, or add a reviewed name to EXTERN_COV_ALLOW.");
        std::process::exit(1);
    }

    let existing = if args.baseline.exists() {
        Some(Baseline::parse(
            &fs::read_to_string(&args.baseline).map_err(|e| format!("reading {}: {e}", args.baseline.display()))?,
        )?)
    } else {
        None
    };

    let (epsilon, floor, excludes) = existing.as_ref().map_or_else(
        || {
            (
                DEFAULT_EPSILON_PCT,
                DEFAULT_NEW_FILE_FLOOR_PCT,
                DEFAULT_EXCLUDE_PREFIXES
                    .iter()
                    .map(|s| (*s).to_owned())
                    .collect::<Vec<_>>(),
            )
        },
        |b| (b.epsilon_pct, b.new_file_floor_pct, b.exclude_prefixes.clone()),
    );

    let current = parse_lcov_scoped(&lcov_text, &root, &excludes);
    if current.is_empty() {
        return Err(format!(
            "no in-scope coverage found in {} — wrong --workspace-root ({root}) or empty lcov?",
            args.lcov.display()
        )
        .into());
    }

    let (cov, tot) = overall(&current);
    let overall_pct = pct(cov, tot).unwrap_or(0.0);

    // First run: seed the baseline from the current measurement without enforcing
    // the floor. The ratchet tightens upward from today's state.
    let Some(existing) = existing else {
        let seeded = Baseline {
            epsilon_pct: epsilon,
            new_file_floor_pct: floor,
            exclude_prefixes: excludes,
            files: current
                .iter()
                .filter_map(|(p, &(c, t))| pct(c, t).map(|v| (p.clone(), v)))
                .collect(),
            acks: Acks::default(),
        };
        fs::write(&args.baseline, seeded.render()).map_err(|e| format!("writing {}: {e}", args.baseline.display()))?;
        println!(
            "coverage-check: seeded baseline {} from {} files (overall {overall_pct:.2}% = {cov}/{tot} lines).",
            args.baseline.display(),
            seeded.files.len(),
        );
        println!("  Commit it. Future runs gate that no file's coverage drops and new files reach {floor:.2}%.");
        return Ok(());
    };

    let ev = evaluate(&current, epsilon, floor, &existing.files, &existing.acks);
    print_report(&current, &existing.files, &ev, overall_pct, cov, tot);

    if !ev.passed() {
        std::process::exit(1);
    }

    // The rewrite also drops the ack lines: they served this run.
    if ev.baseline_changed(&existing.files) || !existing.acks.is_empty() {
        let next = Baseline {
            epsilon_pct: epsilon,
            new_file_floor_pct: floor,
            exclude_prefixes: existing.exclude_prefixes.clone(),
            files: ev.next_files.clone(),
            acks: Acks::default(),
        };
        fs::write(&args.baseline, next.render()).map_err(|e| format!("writing {}: {e}", args.baseline.display()))?;
        println!(
            "\ncoverage-check: baseline RAISED ({} file(s) up, {} new, {} removed) — commit {}.",
            ev.raised.iter().filter(|(_, old, _)| old.is_some()).count(),
            ev.raised.iter().filter(|(_, old, _)| old.is_none()).count(),
            ev.removed.len(),
            args.baseline.display(),
        );
    } else {
        println!("\ncoverage-check: OK — coverage held at {overall_pct:.2}% ({cov}/{tot} lines).");
    }
    Ok(())
}

/// Print the human-facing report: regressions and floor violations first (the
/// actionable failures), then the improvements, then the overall figure.
fn print_report(
    current: &BTreeMap<String, (u64, u64)>,
    baseline: &BTreeMap<String, f64>,
    ev: &Evaluation,
    overall_pct: f64,
    cov: u64,
    tot: u64,
) {
    for (path, base, cur) in &ev.regressions {
        println!("REGRESSION  {path}: {cur:.2}% < baseline {base:.2}% (add tests or revert)");
    }
    for (path, cur, floor) in &ev.below_floor {
        println!("BELOW FLOOR {path}: new file at {cur:.2}% < required {floor:.2}%");
    }
    if let Some((dropped, new)) = &ev.unacked {
        println!(
            "UNACKED     dropped from the baseline: {}; new: {}",
            dropped.join(" "),
            new.join(" ")
        );
        println!("            a rename? add `renamed <old> <new>` to the baseline; a deletion? add `removed <old>`");
    }
    for line in &ev.stale_acks {
        println!("STALE ACK   `{line}`: its old path is no dropped baseline entry, or its new path is not measured");
    }
    for (path, old, cur) in &ev.raised {
        match old {
            Some(o) => println!("raised      {path}: {o:.2}% -> {cur:.2}%"),
            None => println!("new         {path}: {cur:.2}%"),
        }
    }
    for path in &ev.removed {
        let was = baseline.get(path).copied().unwrap_or(0.0);
        println!("removed     {path}: was {was:.2}% (dropped from baseline)");
    }
    let _ = current; // reserved for a future full per-file dump; counts come from overall()
    println!("---");
    println!(
        "overall: {overall_pct:.2}% ({cov}/{tot} lines over {} files)",
        current.len()
    );
}

#[cfg(test)]
mod tests {
    use super::*;

    fn counts(pairs: &[(&str, u64, u64)]) -> BTreeMap<String, (u64, u64)> {
        pairs.iter().map(|(p, c, t)| ((*p).to_owned(), (*c, *t))).collect()
    }

    fn base(pairs: &[(&str, f64)]) -> BTreeMap<String, f64> {
        pairs.iter().map(|(p, v)| ((*p).to_owned(), *v)).collect()
    }

    // Float equality with a tiny tolerance: the values under test are exact 2-decimal
    // percentages, but `clippy::float_cmp` (pedantic) rejects bare `==`/`assert_eq!`.
    fn approx(a: f64, b: f64) -> bool {
        (a - b).abs() < 1e-9
    }

    #[test]
    fn drop_beyond_epsilon_is_a_regression() {
        // 8/10 = 80% against a 90% baseline -> regression.
        let cur = counts(&[("crates/a/src/x.rs", 8, 10)]);
        let ev = evaluate(
            &cur,
            0.10,
            80.0,
            &base(&[("crates/a/src/x.rs", 90.0)]),
            &Acks::default(),
        );
        assert!(!ev.passed());
        assert_eq!(ev.regressions.len(), 1);
        // Gate fails -> baseline is held at the old floor, not lowered.
        assert!(approx(ev.next_files["crates/a/src/x.rs"], 90.0));
    }

    #[test]
    fn jitter_within_epsilon_neither_fails_nor_churns() {
        // 89.95% vs 90.00% baseline, epsilon 0.10 -> stable, baseline unchanged.
        let cur = counts(&[("crates/a/src/x.rs", 1799, 2000)]); // 89.95%
        let prev = base(&[("crates/a/src/x.rs", 90.0)]);
        let ev = evaluate(&cur, 0.10, 80.0, &prev, &Acks::default());
        assert!(ev.passed());
        assert!(!ev.baseline_changed(&prev), "within epsilon must not rewrite");
        assert!(approx(ev.next_files["crates/a/src/x.rs"], 90.0));
    }

    #[test]
    fn rise_beyond_epsilon_raises_the_baseline() {
        let cur = counts(&[("crates/a/src/x.rs", 10, 10)]); // 100%
        let prev = base(&[("crates/a/src/x.rs", 90.0)]);
        let ev = evaluate(&cur, 0.10, 80.0, &prev, &Acks::default());
        assert!(ev.passed());
        assert!(ev.baseline_changed(&prev));
        assert!(approx(ev.next_files["crates/a/src/x.rs"], 100.0));
        assert_eq!(ev.raised, vec![("crates/a/src/x.rs".to_owned(), Some(90.0), 100.0)]);
    }

    #[test]
    fn new_file_below_floor_fails() {
        let cur = counts(&[("crates/a/src/new.rs", 1, 10)]); // 10%
        let ev = evaluate(&cur, 0.10, 80.0, &BTreeMap::new(), &Acks::default());
        assert!(!ev.passed());
        assert_eq!(ev.below_floor.len(), 1);
    }

    #[test]
    fn new_file_meeting_floor_is_added() {
        let cur = counts(&[("crates/a/src/new.rs", 9, 10)]); // 90%
        let ev = evaluate(&cur, 0.10, 80.0, &BTreeMap::new(), &Acks::default());
        assert!(ev.passed());
        assert!(approx(ev.next_files["crates/a/src/new.rs"], 90.0));
        assert_eq!(ev.raised, vec![("crates/a/src/new.rs".to_owned(), None, 90.0)]);
    }

    #[test]
    fn removed_file_is_dropped_not_failed() {
        let cur = counts(&[("crates/a/src/x.rs", 10, 10)]);
        let prev = base(&[("crates/a/src/x.rs", 100.0), ("crates/a/src/gone.rs", 100.0)]);
        let ev = evaluate(&cur, 0.10, 80.0, &prev, &Acks::default());
        assert!(ev.passed());
        assert_eq!(ev.removed, vec!["crates/a/src/gone.rs".to_owned()]);
        assert!(!ev.next_files.contains_key("crates/a/src/gone.rs"));
        assert!(ev.baseline_changed(&prev));
    }

    #[test]
    fn parse_lcov_relativises_and_scopes() {
        let root = "/work/repo";
        let text = "\
SF:/work/repo/crates/zanshin-ffi/src/repo.rs\nDA:1,1\nDA:2,0\nend_of_record\n\
SF:/work/repo/crates/xtask/src/main.rs\nDA:1,1\nend_of_record\n\
SF:/home/u/.rustup/toolchains/x/lib/std.rs\nDA:1,1\nend_of_record\n";
        let scoped = parse_lcov_scoped(text, root, &["crates/xtask/".to_owned()]);
        // Only the in-scope ffi file survives: xtask excluded, stdlib out of workspace.
        assert_eq!(scoped.len(), 1);
        assert_eq!(scoped["crates/zanshin-ffi/src/repo.rs"], (1, 2));
    }

    #[test]
    fn baseline_round_trips_through_parse_and_render() {
        let mut b = Baseline {
            epsilon_pct: 0.10,
            new_file_floor_pct: 80.0,
            exclude_prefixes: vec!["crates/xtask/".to_owned()],
            files: base(&[("crates/a/src/x.rs", 92.31), ("crates/a/src/y.rs", 100.0)]),
            acks: Acks::default(),
        };
        let parsed = Baseline::parse(&b.render()).expect("render output parses");
        assert!(approx(parsed.epsilon_pct, b.epsilon_pct));
        assert!(approx(parsed.new_file_floor_pct, b.new_file_floor_pct));
        assert_eq!(parsed.exclude_prefixes, b.exclude_prefixes);
        assert_eq!(parsed.files, b.files);
        // Empty exclude list falls back to the documented defaults.
        b.exclude_prefixes.clear();
        let reparsed = Baseline::parse(&b.render()).expect("parses");
        assert_eq!(reparsed.exclude_prefixes.len(), DEFAULT_EXCLUDE_PREFIXES.len());
    }

    fn acks(text: &str) -> Acks {
        Baseline::parse(text).expect("ack lines parse").acks
    }

    #[test]
    fn ack_lines_parse_and_never_render() {
        let b = Baseline::parse(
            "crates/a/src/a.rs = 90.00\nrenamed crates/a/src/a.rs crates/a/src/b.rs\nremoved crates/a/src/c.rs\n",
        )
        .expect("parses");
        assert_eq!(b.acks.renamed["crates/a/src/b.rs"], "crates/a/src/a.rs");
        assert!(b.acks.removed.contains("crates/a/src/c.rs"));
        let rendered = b.render();
        assert!(
            !rendered.contains("renamed") && !rendered.contains("removed"),
            "{rendered}"
        );
        assert!(Baseline::parse("renamed crates/a/src/a.rs\n").is_err());
    }

    #[test]
    fn a_drop_plus_an_add_without_an_ack_fails_naming_both() {
        let cur = counts(&[("crates/a/src/b.rs", 10, 10)]);
        let ev = evaluate(
            &cur,
            0.10,
            80.0,
            &base(&[("crates/a/src/a.rs", 90.0)]),
            &Acks::default(),
        );
        assert!(!ev.passed());
        assert_eq!(
            ev.unacked,
            Some((
                vec!["crates/a/src/a.rs".to_owned()],
                vec!["crates/a/src/b.rs".to_owned()]
            ))
        );
    }

    #[test]
    fn a_renamed_file_must_reach_the_old_value() {
        let prev = base(&[("crates/a/src/a.rs", 95.0)]);
        let renamed = acks("renamed crates/a/src/a.rs crates/a/src/b.rs\n");
        // 90% would pass the 80% floor of a new file, but not a.rs's 95%.
        let ev = evaluate(&counts(&[("crates/a/src/b.rs", 9, 10)]), 0.10, 80.0, &prev, &renamed);
        assert!(!ev.passed());
        assert_eq!(ev.regressions, vec![("crates/a/src/b.rs".to_owned(), 95.0, 90.0)]);

        let ev = evaluate(&counts(&[("crates/a/src/b.rs", 19, 20)]), 0.10, 80.0, &prev, &renamed);
        assert!(ev.passed());
        assert_eq!(ev.next_files, base(&[("crates/a/src/b.rs", 95.0)]));
    }

    #[test]
    fn a_removed_ack_drops_the_entry_and_the_new_file_needs_the_floor() {
        let prev = base(&[("crates/a/src/a.rs", 95.0)]);
        let removed = acks("removed crates/a/src/a.rs\n");
        let ev = evaluate(&counts(&[("crates/a/src/b.rs", 9, 10)]), 0.10, 80.0, &prev, &removed);
        assert!(ev.passed());
        assert_eq!(ev.next_files, base(&[("crates/a/src/b.rs", 90.0)]));
        let ev = evaluate(&counts(&[("crates/a/src/b.rs", 1, 10)]), 0.10, 80.0, &prev, &removed);
        assert_eq!(ev.below_floor.len(), 1);
    }

    #[test]
    fn a_renamed_ack_covers_its_drop_beside_an_unrelated_new_file() {
        let prev = base(&[("crates/a/src/a.rs", 90.0)]);
        let renamed = acks("renamed crates/a/src/a.rs crates/a/src/b.rs\n");
        let cur = counts(&[("crates/a/src/b.rs", 9, 10), ("crates/a/src/c.rs", 9, 10)]);
        let ev = evaluate(&cur, 0.10, 80.0, &prev, &renamed);
        assert!(ev.passed());
        assert_eq!(ev.unacked, None);
    }

    #[test]
    fn an_ack_that_matches_nothing_fails_naming_its_line() {
        let prev = base(&[("crates/a/src/a.rs", 95.0), ("crates/a/src/kept.rs", 90.0)]);
        let cur = counts(&[("crates/a/src/b.rs", 9, 10), ("crates/a/src/kept.rs", 9, 10)]);
        // A typo in the new path must not ack the drop of a.rs.
        let ev = evaluate(
            &cur,
            0.10,
            80.0,
            &prev,
            &acks("renamed crates/a/src/a.rs crates/a/src/bb.rs\n"),
        );
        assert!(!ev.passed());
        assert_eq!(ev.stale_acks, ["renamed crates/a/src/a.rs crates/a/src/bb.rs"]);
        // `renamed` from an entry still measured.
        let ev = evaluate(
            &cur,
            0.10,
            80.0,
            &prev,
            &acks("removed crates/a/src/a.rs\nrenamed crates/a/src/kept.rs crates/a/src/b.rs\n"),
        );
        assert_eq!(ev.stale_acks, ["renamed crates/a/src/kept.rs crates/a/src/b.rs"]);
        // `removed` of an entry still measured, or of no baseline entry at all.
        let ev = evaluate(
            &cur,
            0.10,
            80.0,
            &prev,
            &acks("removed crates/a/src/a.rs\nremoved crates/a/src/kept.rs\nremoved crates/a/src/x.rs\n"),
        );
        assert_eq!(
            ev.stale_acks,
            ["removed crates/a/src/kept.rs", "removed crates/a/src/x.rs"]
        );
        assert!(!ev.passed());
    }

    #[test]
    fn extern_fns_are_found_in_every_rs_file_and_fn_pointer_types_are_not() {
        let src = tempfile::tempdir().expect("tempdir");
        fs::create_dir(src.path().join("sub")).expect("create a dir");
        fs::write(
            src.path().join("lib.rs"),
            "pub unsafe extern \"C\" fn zanshin_a(x: u8) {}\ntype Cb = extern \"C\" fn(u8);\n",
        )
        .expect("write");
        fs::write(src.path().join("sub/b.rs"), "pub extern \"C\" fn zanshin_b2() {}\n").expect("write");
        fs::write(src.path().join("notes.txt"), "extern \"C\" fn zanshin_c() {}\n").expect("write");
        assert_eq!(
            extern_fns(src.path()).expect("reads"),
            ["zanshin_a", "zanshin_b2"].map(str::to_owned).into()
        );
    }

    #[test]
    fn an_extern_fn_needs_a_positive_fnda_line_unless_allow_listed() {
        let names: BTreeSet<String> = ["zanshin_hit", "zanshin_zero", "zanshin_missing", "zanshin_buffer_free"]
            .map(str::to_owned)
            .into();
        let lcov = "SF:/x/lib.rs\nFNDA:3,zanshin_hit\nFNDA:0,zanshin_zero\nend_of_record\n";
        assert_eq!(uncovered_externs(&names, lcov), ["zanshin_missing", "zanshin_zero"]);
    }
}
