# Mutation testing

Coverage says which lines a test runs, not whether a test notices when such a line does the
wrong thing. [cargo-mutants](https://mutants.rs) asks the second question: it changes the code in
small ways (a function returns a default, `&&` becomes `||`, a `!` is dropped), builds, and runs
the tests. A mutant the tests do not fail on is **missed**: the tests would let that defect
through.

`cargo make mutants` runs it on `zanshin-jj`. It runs on demand only: the gate (`cargo make test`)
never runs it, and no threshold gates its result. Install the tool once:

```sh
cargo install --locked cargo-mutants
```

## Run it

```sh
cargo make mutants                                     # every zanshin-jj file but cancel.rs
cargo make mutants revert                              # one module: crates/zanshin-jj/src/revert.rs
cargo make mutants crates/zanshin-jj/src/revert.rs     # a path or a glob
cargo make mutants revert --list                       # list the mutants, run nothing
cargo make mutants revert --in-place                   # more arguments go to cargo mutants
cargo make mutants revert --in-place --re 'op_description'  # only mutants whose name matches
```

A first argument without a leading `-` names the part to mutate: a module name under
`crates/zanshin-jj/src/`, or a path or glob (anything with a `/` or ending in `.rs`). An unknown
module name stops the task before anything runs. Every other argument goes to `cargo mutants` as
given. A path is read from the repository root; quote a glob, or the shell expands it first.
cargo-make joins the arguments with `;`, so an argument that contains `;` arrives split in two.

The settings are in `.cargo/mutants.toml`, which cargo-mutants reads by default:

- `timeout_multiplier = 3.0`, `minimum_test_timeout = 600`: a mutant gets three times the
  unmutated test run, but at least 10 minutes, before it counts as a timeout. A mutant that makes
  a loop endless ends that way.
- `exclude_globs`: `crates/zanshin-jj/src/cancel.rs` is never mutated. It lists and signals child
  processes through libc; a mutant there could signal a process the tests did not start.
- `output = "target/mutants"`: the results stay in the git-ignored `target/`.

### Copy or in place

By default cargo-mutants copies the source tree to a temporary directory and builds there, with a
`target/` of its own: at least 7 GB for `zanshin-jj` (the one copy run so far filled the disk at
7 GB, still building `jj-lib`), and a cold build first. The checkout stays free
to edit during a run of hours. Check that `$TMPDIR` has that much space before you start. A copy
run that is killed leaves its `cargo-mutants-Zanshin-*.tmp` directory in `$TMPDIR`; delete it.

`--in-place` mutates the checkout itself and reuses its warm `target/`: no extra space, no cold
build. Commit or stash your changes under `crates/zanshin-jj/src/` first, and do not edit the
repository while such a run goes on: cargo-mutants writes each mutant into
the source file and puts the original back afterwards, so an edit to that file is lost, and an
edit elsewhere ends up in the tests of the running mutant. Do not run cargo in the checkout
either: it shares the `target/`, so `cargo make test` waits for the run's build lock or tests the
current mutant instead of your code. After an in-place run `git status` shows
no change under `crates/zanshin-jj/src/`; when it does (a run killed in the middle), restore the
file with `git restore`. That discards every uncommitted change to the file, which is why your own
changes must be committed or stashed before the run.

More parallel jobs (`--jobs`, `CARGO_MUTANTS_JOBS`) gain little: one test run of `zanshin-jj`
already keeps every core busy.

## What it costs

Every mutant costs one incremental build of `zanshin-jj` (4 to 15 s) and one `cargo test -p
zanshin-jj`. The unmutated suite takes about 6.5 minutes (measured 2026-12-02: 385 to 406 s, nearly
all of it the `it` integration binary), and every run starts with it as the baseline. What a
mutant costs depends on which test notices it:

| Outcome | Cost per mutant |
|---------|-----------------|
| unviable (does not compile) | 1 to 3 s |
| caught by an inline unit test | about 30 s: cargo stops before the `it` binary |
| caught only by the `it` binary, or missed | 6.5 to 7 min: the `it` binary runs to its end |

The three sample runs below averaged 2.6 minutes per mutant, not counting their baselines. A full
run has 2918 mutants (every file but `cancel.rs`): about 5 days at one job if the rest of the
crate has the sample's mix, and 13 to 14 days if every mutant runs the whole suite. Run one
module, or a few, at a time.

## Read the result

The task ends with four lists, each grouped by file, with line and column and what was changed:

- **missed**: the tests passed with the mutant in place. If the change alters what the verb
  writes, refuses or returns, a test is missing: write it, apply the mutant by hand, and see the
  test fail. If it does not (the result stays equal, or only text no one reads changes), note why.
- **timeout**: the tests ran past the time limit, usually an endless loop. Count it as caught,
  unless the tests merely ran slow.
- **caught**: a test failed. Good.
- **unviable**: the mutant does not compile. Nothing to do.

The task exits non-zero when a mutant is missed or timed out; the lists print either way. Exit
code 4 means the unmutated baseline failed and no mutant ran: the task prints no lists, and the
cause is in `target/mutants/mutants.out/log/`.
Everything else is in `target/mutants/mutants.out/`: `outcomes.json` (each mutant with its
outcome and phase durations), `diff/` (each mutant as a patch), `log/` (the build and test output
of each mutant). The previous run's results move to `mutants.out.old`.

To check that a test catches a mutant, rerun only that mutant: `cargo make mutants <module>
--in-place --re '<part of its name>'`. Such a run still pays the 6.5-minute baseline first; when
the unmutated suite is known to pass, add `--baseline=skip --timeout 1200` to skip it.

## Sample runs

The three smallest verb modules, run `--in-place` on 2026-12-02 and 2026-12-03:

| Module | Mutants | Caught | Unviable | Missed | Wall time |
|--------|---------|--------|----------|--------|-----------|
| `revert` | 19 | 14 | 5 | 0 | 38 min |
| `duplicate` | 13 | 10 | 3 | 0 | 48 min |
| `parallelize` | 4 | 3 | 1 | 0 | 28 min |

No mutant was missed. To check that the task reports a miss, one assertion was removed: the only
test that caught `check_duplicate_args` → `Ok(())` lost it, and the rerun of that mutant reported
it missed and exited non-zero.
