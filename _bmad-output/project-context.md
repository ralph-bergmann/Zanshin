---
project_name: Zanshin
last_revised: 2026-12-18
---

# Project context

How to write, test and commit code in Zanshin. Read this file in full before you change code.

## Standing documents

Each rule is written down once, in its current form, in one of these documents:

- This file: how to write, test and commit code.
- `_bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md`: the parts of Zanshin, who may call
  whom, the decisions `AD-n`.
- `_bmad-output/implementation-artifacts/design_system/readme.md` and the card (`*.prompt.md`) of each component: what
  the user sees, which means design, wording, windows and components.
- `_bmad-output/initiative-zanshin/glossary.md`: what each thing is called.

How to work with them:

- A new decision replaces the old text. Git keeps the history. A name and a date after a rule, such as
  "(Ralph, 2026-10-23)", say that the point is decided.
- A story may change the design rules and cards of the components it touches, and each of these documents that its
  ticket names. Every other correction goes to Ralph with its exact text, and after his yes into a commit of its own.
- These documents win over the older ones in `_bmad-output/initiative-zanshin/`: the PRD, the research and
  `archive-v6/`. When two documents contradict each other, or a ticket contradicts one, say so. Never choose silently.
- When two solutions are both valid, take the one this file names first. If it names none, take the more restrictive
  one.
- The reasons and the evidence for decisions are in `docs/adr/`.
- Comments and manifests cite ids. `FR-JJ-16` or `NFR-R-2` is a requirement of
  `_bmad-output/initiative-zanshin/prd-zanshin/prd-zanshin.md`, and `AR-AD-n` is `AD-n`. Three more are older names for
  rules that still apply: `AR-AP-1`, never start the `jj` CLI (section "zanshin-jj"), `AR-AP-7`, generated files only
  through `cargo make codegen` (AR-P-6), and `AR-G-5`, the watcher before `zanshin_repo_open` returns (AD-5).
- This file must stay under 50,000 bytes, so that one read shows all of it.

## Scope

- Zanshin runs on macOS only. Windows and Linux are not goals.
- Claude builds the Flutter UI too (Ralph, 2026-10-14). UI code must be written only in a story that asks for it.
- Zanshin is 0.x, so a breaking change must be made in place: change the type, function or schema, delete the old form
  and update every caller in the same change. No `_v2` names, no version field on the wire.
- Code quality must never be put off. Only these things wait for the release: code signing, notarization, Sparkle
  updates, GitHub Releases, reproducible builds, the gate's licence check (`cargo deny check licenses`, `pana`) and its
  performance limits.
- Never write code and never compute a value "in case the UI needs it". Compute a value when something asks for it.

## Technology Stack & Versions

The versions are in `rust-toolchain.toml`, the root `Cargo.toml` and each `pubspec.yaml`.
`docs/development-setup.md` says how to install the tools. The reasons behind some versions:

- Flutter must come from the `main` channel, also called `master`, because Zanshin opens its windows through Flutter's
  windowing API. Look at this again when that API works in a stable version. One Flutter is installed for the whole Mac,
  without FVM, and Dart is the one it brings.
- After an update of Flutter, go through `docs/app-check.md` in the running app (Ralph, 2026-12-19). In a test we hand
  our code the events that macOS would send, so no test sees when Flutter and macOS no longer work together.
- The crate `flatbuffers` must have exactly the version of the installed `flatc`, and the package `flat_buffers` must
  stay on the same version line, because generated code and runtime must match. All three move together.
- `notify` must stay below 8.2.1. With a newer one the release build of the library does not load. `deny.toml` holds the
  ban and its reason.
- `widgetbook` must stay at exactly 3.25.0. Version 4 starts only through `runApp`, which our runner without a view
  cannot run.
- jj-lib is built with its `watchman` feature, as the jj CLI is, so a user's `fsmonitor.backend = "watchman"` works.
  When the Watchman daemon does not answer, jj-lib scans all files. Zanshin never bundles or starts the daemon. Looking
  for it is put off (`FR-FFI-7`), and the app must work without it.

### Version pinning rules

- Pin exactly (`=x.y.z`) the `jj-*` crates, a crate that must have the version jj uses, and a crate whose next version
  can break us, such as `flatbuffers`. Use a caret for the others. Never use a wildcard: `cargo deny` fails on it.
- The thirteen `jj-*` crates have one version and move together ("Pin bump" below).
- No `[patch.crates-io]` in 0.x. If a fork is needed, an issue must say when it can go, and the patch entry must link
  it.

## Rules by language and part

### Rust

- `clippy::pedantic` runs on the whole workspace, and every warning fails the gate. Fix a warning by changing the code:
  split the function, group the arguments into a struct, extract a helper. `#[allow(...)]` is the last resort, for a
  lint that is wrong at that place, and must have a `// WHY:` comment. `#![allow(...)]` for a whole crate is only for a
  lint that does not fit what the crate is, and the top of `lib.rs` must say why.
- `unsafe` must appear only in `crates/zanshin-ffi`, at the C boundary, and in `crates/zanshin-jj/src/cancel.rs`, which
  finds and stops git's child processes through system calls (Ralph, 2026-11-30). Tests and benches also use it, to
  set the environment. Every `unsafe` block must have a `// SAFETY:` comment that says what must hold.
- Code that an FFI call can reach must not panic: no `unwrap()`, no `expect()`, no `panic!()`. The boundary catches a
  panic and reports `internal.panic`. That is the safety net, not a way to handle errors.
- Errors must be types with `thiserror::Error`. Only `zanshin-ffi` turns them into error codes (AR-P-4).

### Dart

- The root `analysis_options.yaml` holds the lint rules of all packages: `flutter_lints`, a list of single rules, and
  two analyzer plugins. `inject_lints` comes from pub.dev and has the rules for dependency injection. `extra_lints`
  comes from Ralph's checkout beside this repository and has rules for widgets, state and code.
- The lint rules apply to all code, and every finding fails the gate (Ralph, 2026-11-29). The exceptions are an
  `// ignore:` with a comment that says why, and an `exclude` entry in an `analysis_options.yaml`.
- To check one package, run `cargo xtask dart-analyze` in its folder, as the gate does. A plain `dart analyze` can skip
  the plugins and still report nothing.
- A file must hold at most one public widget and must be named after its first public class, enum, extension or mixin. A
  file that mainly holds functions keeps a name that describes them, with
  `// ignore_for_file: extra_lints/prefer_match_file_name` and the reason (Ralph, 2026-11-29).
- No topic dividers (`// ---- name ----`) inside a class. The rule `member_ordering` sorts the members and would leave
  the dividers behind. Between top-level declarations they are fine.
- A function type must get a public typedef with a `///` comment when one of these is true (Ralph, 2026-11-29):
  - It is a binding key of inject.dart. A lint checks this one.
  - Signatures in two or more files use a callback with the same meaning.
  - It belongs to the public contract of a package, beyond one widget parameter.

  Build it on Flutter's generic typedef (`typedef OpenUrl = AsyncValueSetter<Uri>;`), in `zanshin_core` on those in
  `lib/src/void_callback.dart`. A callback of one file keeps the generic typedef. Never add a private typedef that only
  renames one.
- `dart:ffi` must be imported only in `packages/zanshin_core/lib/src/ffi/` and the tests beside it, `test/ffi/`.
- Production code, which is every `lib/`, must start a child process only with `ProcessStartMode.detached` or
  `.detachedWithStdio`, or from Rust. While Dart has any other child, the VM waits for every child of the process. It
  can then take the exit status of one that the Rust library started (`fix`'s tool, jj-lib's `git`), and the library
  fails with ECHILD. `app/test/process_spawn_guard_test.dart` checks this.
- Test code may start other children, and `dart test` has one itself. So a Dart test must not rely on the exit status of
  a child the library starts: use a tool that cannot start, and test real tool runs in Rust.
- Never use `Isolate.run` for repeated work. Send the work to the worker isolate as a `WorkerCommand` (AD-4). The worker
  itself uses `Isolate.run`, once per call, for the calls that AD-4 names. The minimap (`graph_minimap.dart`) and the
  router of the graph's edges (`graph_edge_painter.dart`) break this rule. They have no exception: a benchmark must
  first compare `Isolate.run` with a lasting helper isolate (Ralph, 2026-11-30).
- Use an API marked `@experimental`, `@Deprecated` or `@internal` only with one `// ignore:` that names the diagnostic
  and a `// WHY:` line above it. A file built on Flutter's windowing API has one `// ignore_for_file:` at its top
  instead, below a comment with the reason.

### FFI

AD-1 to AD-4 say what crosses between Rust and Dart, and in which form. How to write it:

- **Names (AR-P-1):** A function must be named `zanshin_` plus the jj command path, verbatim: `jj bookmark create` is
  `zanshin_bookmark_create` (Ralph, 2026-11-30). A function without a jj command is `zanshin_<noun>_<verb>`. Every
  `_open` must have a `_close`. Functions that already exist keep their names.
- **Fields (AR-P-2):** Fields in `schemas/envelope.fbs` must be `snake_case`. `flatc` makes `lowerCamelCase` getters for
  Dart. Nothing is mapped by hand.
- **Memory:** What Rust returns, Rust allocated. Dart must give it back exactly once: a string with
  `zanshin_string_free`, a buffer with `zanshin_buffer_free`, or through `FfiBuffer`. What Dart passes in belongs to
  Dart, and Rust must read it only during the call. Memory freed by the wrong side crashes far away from the mistake.
- **Finalizers:** A Dart object that owns something of Rust's must be closed by the code that holds it. It must also
  have a finalizer as the safety net: a `NativeFinalizer` where a C function can free the thing (`FfiBuffer`), a Dart
  `Finalizer` where the worker has to do it (`RepoHandle`).
- **Signals from Rust to Dart** must go only through `NativeCallable.listener`. Watcher events and progress use the same
  one, with no special-case channels. The callable lives as long as the worker isolate: unregister it in Rust first,
  then close it.
- `extern "C"` must appear only in `crates/zanshin-ffi`, the only library that Dart loads.
  `packages/zanshin_core/hook/build.dart` is the only build hook, and it builds only that crate.
- Never use `flutter_rust_bridge` or a similar layer. cbindgen and ffigen are a deliberate choice.
- After a change to an `extern "C"` signature or to the schema, run `cargo make codegen` (AR-P-6).

### zanshin-jj

- All access to jj must go through this crate and jj-lib. Production code must never start the `jj` CLI or read its
  output. Only the fixture setup and the tests in `crates/zanshin-parity` may run `jj`.
- No other crate that ships may import `jj_lib`. The tools `xtask`, `test-helpers` and `zanshin-parity` do, and they
  never ship. No type of `jj_lib` or `jj_cli` may appear in the public API of this crate. When jj-lib changes, this
  crate must absorb the change.
- The library of `jj-cli` is used for its template engine, its error type for revsets and its built-in config defaults.
  Never use its `CliRunner`, its `Ui` or a command.
- The public API must be sync. Async functions of jj-lib run inside the crate through `pollster::block_on`. Never use
  `tokio`: the worker isolate already keeps the UI free.
- **Behave like the jj CLI** at the pinned tag: which verbs exist, what they require, what they refuse, what they write
  into the operation log and to disk, which defaults they apply. That includes files outside the repository:
  `jj git remote rename`, for example, also rewrites the repository's own jj config, which is in jj's config folder.
  Read it in `../jj` (`CLAUDE.md`, "jj source reference"). Zanshin replaces only the terminal: no editor, pager, prompt
  or status text. A verb that asks in the terminal takes the user's selection from the UI as a `TreeId`.
- When a finding's fix is to match the CLI, it is decided: fix it, do not ask (Ralph, 2026-10-23). Only product and UI
  questions go to Ralph.
- Deliberate differences exist only by Ralph's decision:
  - `file_edit` refuses a path below an existing file (`jj.invalid_input`). The CLI's editor flow lets jj-lib replace
    that file with a folder without a word (Ralph, 2026-10-26).
  - `parallelize` refuses a set with the root commit as immutable. The CLI panics (Ralph, 2026-10-26).
- **Never decide for the user.** Where the CLI leaves a path, a revset, a destination or a flag to the user, the verb
  and the FFI must pass it through, and the UI must offer it. The field may start with a default that the CLI itself
  applies, where the user sees it and can change it.
- **The parity oracle** (`crates/zanshin-parity/tests/oracle/`) compares Zanshin with the stock `jj` at the pinned
  version. A scenario runs the same operation through both, on two equal repositories, and compares the two states
  through jj-lib. Other tests run both on one repository and compare what the CLI prints: refusals, hints, the diff, the
  log, the tag list. They also run the commands that the graph's menus show. A new verb must bring its scenarios, in
  `scenarios.rs` or `git_scenarios.rs`: they are its acceptance criteria.
- The diff must be jj's own color-words output (Ralph, 2026-11-12). `crates/zanshin-jj/src/hunks.rs` is a port of
  `cli/src/diff_util.rs` and reads `diff.color-words.*` from the user's jj config. The oracle compares its lines with
  `jj diff --color=debug`. No second word diff, no `ui.diff-formatter`, no `:git` layout and no syntax colors. The
  setting `diffWordMarks` only changes how the view draws jj's marks (Ralph, 2026-11-14).

#### Pin bump

The steps for a new jj version:

1. Move all thirteen `jj-*` crates in the root `Cargo.toml` together, and the crates whose `# WHY:` comment says that
   they follow jj's version. The oracle's `every_jj_crate_in_the_lock_is_pinned_exactly` fails on a `jj-*` crate that is
   not pinned there or that `crates/zanshin-parity` does not name as a dependency.
2. Move the tag for `../jj` in `CLAUDE.md`.
3. Run `cargo make test`.
4. Sort every failure of the oracle:
   - `UNEXPECTED`: port the CLI's change, or enter it in `ledger.rs` with reason, reference and both values, or propose
     a story.
   - `CHANGED`: a difference in the ledger now shows other values. Fix it, or update the values with a reason.
   - `STALE`: the difference is gone. Remove the entry.
5. Check by hand what the oracle cannot see: the codes and most texts of refusals and warnings (a scenario compares only
   whether a call refuses and how many warnings it gives), most calls that only read, what a real network adds to fetch,
   push and clone, such as signing in and progress, and verbs without a scenario. Look also for commands and options
   that the CLI has gained, lost or changed, because our verbs follow its commands.
6. Check two ported readers that no test covers completely. `render_span` in `revset.rs` reads the position of an error
   out of pest's text. Switch to an accessor if jj-lib has one by then. `cli_command.rs` maps verbs to commands. Its
   test finds a command that was renamed or removed, but neither a new verb nor a changed mapping (Ralph, 2026-10-26).
7. Compare the ported move planner in `rebase.rs` (`planned_parents`, `TargetGraph`, `new_children`, `children_parents`)
   with jj-lib's `rewrite.rs::compute_move_commits` and its private helpers. The test beside it covers only the shapes
   it builds (Ralph, 2026-11-03).
8. Point `jjDocumentationUrl` (`app/lib/src/links.dart`) and its two tests to the new tag's documentation
   (Ralph, 2026-11-07).
9. Look up again what the CLI says when a verb writes no operation. Update the table and its citations in
   `app/lib/src/features/graph/graph_toasts.dart` (`_noOpWords`, `_nothingChanged`, `_noOpText`)
   (Ralph, 2026-12-05).

### Adding a verb

A verb is a call that changes something, as one jj command does (AD-8). Each step brings its tests:

1. `schemas/envelope.fbs`: the request and the answer. Then run `cargo make codegen`, because step 3 builds on the
   generated code.
2. `zanshin-jj`: the call, with its scenarios in the parity oracle. What verbs share is there already: `repo.rs` (the
   start of a call), `snapshot.rs` (snapshot and head), `mutate.rs` (the end of a transaction), `config.rs`,
   `revset.rs`, `template.rs`, `warning.rs`, and smaller parts in `op_support.rs`, `wc_ops.rs` and `stale.rs`.
3. `zanshin-ffi`: the C function. `docs/ffi-abi.md` describes it, and `EXPECTED_EXPORTS` in
   `tests/it/ffi_abi_doc_sync.rs` counts it. A new error code goes into `docs/rust-error-codes.md`.
4. `cargo make codegen` again, for the C header and its Dart bindings.
5. `zanshin_core`: the function in `lib/src/ffi/` that calls C and reads the answer, the `WorkerCommand` with its case
   and handler in `zanshin_worker.dart`, the method on `ZanshinWorker` that sends it, the method on `RepoHandle` that
   calls this one, and the export of new types in `zanshin_core.dart`. A `switch` that misses the command does not
   compile. Nothing checks two other things. A command with a handle must implement `HandleScopedCommand`, else it runs
   beside a fetch, push or `fix` on the same handle (AD-4). If it runs on a helper isolate, it must also be named in
   `_isNetwork`.
6. The app: the runner of its kind (AD-13). For the graph that is a `GraphAction` with its case in `RepoGraphActions`,
   the words of its toast (`graph_toasts.dart`) and its name for Undo and Redo (`AppMenuModel.actionName`). Some places
   have a default, so the code compiles although they miss the action, such as what is selected after it. Look through
   `graph_view_model.dart`, `graph_toasts.dart`, `graph_outcome_names.dart`, `graph_actions.dart` and `graph_drag.dart`
   in `features/graph/`, and `app_menu_model.dart` in the frame. For a verb that tracks or untracks, look also at
   `ref_action_tooltips.dart` and `bookmark_row_tile.dart`.

### UI

- The controls are in `packages/zanshin_ui/lib/src/controls/`. They build on Flutter's widgets layer and one state core,
  `ZsControlCore`. Only the two text fields wrap the `TextField` of `material_ui`. The app must import the controls
  from `package:zanshin_ui/zanshin_ui.dart`.
- Every control must have an optional `identifier`, which becomes `Semantics(identifier:)`. Tests and agents must find a
  control by identifier or text, never by coordinates: those hit the first view, not the window of the control.
- Only `ZsChangeId` may show a change ID: the unique prefix bold, then the rest, then `/n` in bold when the change is
  divergent or hidden. Only `ZsCommitId` may show a commit ID in its short form: 8 characters, the unique prefix bold.
  Toasts and the Push window name a commit with 12 characters, as jj does, and jj's own sentences stay as jj wrote
  them. `app/test/change_id_guard_test.dart` checks this.
- `/n` moves when a change is edited, so a verb must be run with the commit ID.
- A widget of the app reads its texts through `context.l10n`, code without a context through `platformStrings()`, and a
  widget of `zanshin_ui` through `zsStrings(context)`. AD-12 says which texts belong in an ARB file. After a change to
  such a file, run `flutter gen-l10n` in `app/` or `packages/zanshin_ui/` and commit the result. Every entry must have
  an `@key` with a description, and plurals and placeholders must use ICU. Dates go through `intl` in the language of
  the texts, after `ensureDateFormatting()`.
- A word of jj's or the name Zanshin stays in the Dart code and must have the mark `// l10n-ignore: <reason>`. A pure
  symbol such as `·` stays there too and needs no mark. `app/test/l10n/hard_coded_strings_test.dart` finds a literal
  without the mark only in `app/lib`, and only on the same line right after a widget such as `Text(` or a named argument
  such as `label:`. Nothing finds the others. `app/test/l10n/text_marks_test.dart` checks the marks and some words of
  every text in both ARB files. The design rules name them ("CONTENT FUNDAMENTALS").

## Testing Rules

### What a test must prove

Decided after the review of the tests (Ralph, 2026-12-01):

- A test for a change of behaviour must be seen failing without the change. Test first is the normal way: write the
  test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that
  test and put it back. A test that passes either way proves nothing. The story's verification notes must name the test
  and the failure seen.
- The test must run at the level of the defect. A defect in a widget is shown by a widget test that taps or types into
  the control and reads the control. Reading the model behind it shows the model only. What jj reads, writes or refuses
  is shown against a real worker or the parity oracle.
- A stand-in (a fake, a fixture, a scripted source) must follow the rule of what it stands in for: what it accepts,
  refuses and returns, and when it answers. A stand-in with a rule of its own hides the defect the test was written for.
  Correct it in the same change that needs it.
- A stand-in with a conformance test (`app/test/conformance/`: one set of expectations, run against the stand-in and the
  real worker) must get the case for its correction there in the same story, seen failing against the old stand-in
  first.
- A test against the real worker must use arguments that differ from jj's defaults. A squash from `@` into its parent
  that moves the only changed file passes with every argument dropped.

### Test layout (AR-P-7)

- Rust tests of private items must be in the module they test (`#[cfg(test)] mod tests` at its end), even when they open
  a repository. Tests that use only the public API must be in the crate's `tests/`. In `zanshin-jj` and `zanshin-ffi`
  that is one binary, `tests/it/main.rs`, with one module per file.
- `test_helpers::pin_test_env()` is the only writer of the environment that the tests of one binary share. Every test
  that reads the environment through jj must call it first. A test that needs another environment, or the FFI event
  sink, must start with `test_helpers::own_process!`. It then runs alone in a child process.
- Dart tests must mirror the folders of `lib/src/`.
- Each payload that crosses the FFI must have a round trip test on both sides with the same values: in Rust beside the
  code that builds it, in Dart in `packages/zanshin_core/test/ffi/`.
- Benchmarks and other code that no test runs must be in `benches/`. In `src/` they would lower the file's coverage.
- No `#[ignore]` and no `skip:` for a test that fails now and then. Make it deterministic or delete it.
- A test's name must say what happens: `repo_open_with_invalid_path_returns_error`, not `test_open_repo_2`.
- A helper must take the expected variant out of a result with `expect`, `expect_err`, an irrefutable `let` or
  `assert!(matches!(…))`, never with a `match` whose other arm only panics. That arm never runs and lowers the file's
  coverage (Ralph, 2026-10-23).

### Property of every test suite

- A suite must give the same result on every Mac, so it must never read the developer's `~/.jjconfig.toml` or
  `~/.gitconfig`.
  The Makefile's tasks pin `JJ_CONFIG`, `GIT_CONFIG_GLOBAL`, `XDG_CONFIG_HOME`, the log folder and jj's user. So run
  single Dart tests with `cargo make test-app <path>` or `cargo make test-core <path>`, not with a plain `flutter test`
  or `dart test`.
- A Dart test must start a real worker only through `startTestWorker`. It fails the test unless `XDG_CONFIG_HOME` is the
  gate's folder, because jj keeps repository config there and an unpinned run writes into the developer's
  `~/.config/jj`. `test_worker_guard_test.dart` in `app` and `zanshin_core` names every file that goes around the
  helper.
- No test may reach the network. A remote is a repository on disk or a server on localhost.
- Tests run in parallel. A Rust test that cannot must start with `test_helpers::own_process!`.

### Worker / isolate testing

A Dart test of the worker must start the real isolate with the real library. Never mock the isolate or the FFI. The
build hook builds the library when the test starts.

### FlatBuffers wire validation

A test must read a buffer only through the generated typed accessors, so that a wrong shape does not compile, and in
Rust it must let the FlatBuffers verifier check the bytes. A fixture that the accessors cannot read is wrong, not the
test. `GraphTopologyView` reads the bytes of a large graph by itself, so its tests must compare every value it reads
with the generated accessors.

### Fixtures

- The repositories for tests are committed archives in `test-fixtures/repos/`: `tiny-3-commits`, `medium-1k-commits`,
  `large-10k-commits` and `real-shapes`. A test must not build them. `cargo xtask gen-fixture` does, as a deliberate
  change that is reviewed.
- `real-shapes` is shaped like a real repository: divergence, a hidden commit, conflicts, merges, an immutable commit, a
  remote (`test-fixtures/repos/README.md`). Rust opens it with `test_helpers::extract_fixture`, Dart with
  `openFixtureRepo`. A UI test in which key, change ID and commit ID must differ builds its layout with
  `recordedFixtureLayout('real-shapes')`.

### Performance assertions

A test must not check a performance budget. A time limit is fine where it proves something else, such as that a cancel
stopped a tool. The budgets `NFR-P-…` of the PRD guide the choice of an algorithm. Measure in `benches/`, on committed
fixtures of known size.

### Mutation testing

It runs on demand, never in the gate: `cargo make mutants [module]` for `zanshin-jj` (`docs/mutation-testing.md`). A
missed mutant that changes what a verb writes, refuses or returns must get a test. Any other must get a line that says
why it does not matter (Ralph, 2026-12-03).

### Coverage ratchet

- `cargo make coverage` measures, per Rust file, the lines that the Rust tests or the tests of `packages/zanshin_core`
  run, and compares them with `coverage-baseline.txt` (`docs/coverage.md`). The gate runs it, and with it both test
  suites, whenever Rust or `zanshin_core` may be affected. Dart lines are not measured.
- A file must not fall below its value, and a new file must reach 80 %. The answer to a failure is more tests. Never
  lower the baseline, and never add an `exclude_prefix` for a file you could test. An `exclude_prefix` for code that no
  test can run, or a limit other than 80 %, must be a deliberate change that is reviewed.
- When coverage rises, the run raises the baseline. Commit `coverage-baseline.txt` with the code that earned it.

## Code Quality & Style Rules

### File & module organization (AR-P-3)

- A Rust file must be named after the thing it handles (`repo.rs`, `status.rs`), never after a layer (`models.rs`,
  `services.rs`, `utils.rs`). No `mod.rs`: `foo.rs` goes beside `foo/`.
- `lib.rs` must hold only re-exports, crate docs, crate attributes and test modules, in `zanshin-ffi` also
  `zanshin_ffi_version`.
- In `zanshin-ffi`, `envelope.rs` builds the envelope, holds the error codes and catches panics. `handle.rs` turns
  handles into pointers and back, and `ffi_strings.rs` hands out strings and buffers. Each other file holds the
  functions of one topic.
- A folder of `lib/src/` gets a barrel file only when that makes imports clearly shorter.

### Names

A new name in code, UI or tickets must be the one the glossary gives the thing. An older name stays until a ticket asks
for the change. Otherwise the conventions of Rust and Dart apply. No prefixes for members or interfaces (`m_`, `I`).

### Error codes (AR-P-4)

- A code must be `<domain>.<reason>` in lower case: `jj.repo_not_found`. The domains in use are `jj`, `graph`, `ffi`,
  `watcher`, `env`, `zanshin` and `internal`.
- In Rust, codes must appear only in `crates/zanshin-ffi/src/envelope.rs`, apart from tests. The other crates return
  typed errors. Dart may build a code only for what Rust does not see, such as an answer it cannot read
  (`ffi.unknown`).
- A code must hold no user data. Paths, ids and messages go into `context`, the CLI's hint lines into `hints`.
- `docs/rust-error-codes.md` is the registry. A change that adds a code must add it there. After the first release a
  code keeps its name and meaning.

### Logging (AR-P-5)

- Only Rust writes logs. `tracing` writes one file per day in `~/Library/Logs/Zanshin/`, from `info` up. `ZANSHIN_LOG`
  sets another level, in the syntax of `RUST_LOG`.
- Everything down to `trace` also goes to stderr, so `flutter run` shows it. Before the release, this output must be
  removed, and `debug` and `trace` must be compiled out.
- Dart has no log of its own. It must hand every record to Rust with `zanshin_log(level, target, message)`, which any
  isolate may call. `log()` of `dart:developer` is only for what happens before that works, such as a worker that does
  not start.
- Levels: `error` when a rule of the FFI is broken, `warn` when Zanshin goes on with less, `info` for the start and end
  of things, `debug` and `trace` for details.
- User data, such as file contents, descriptions, paths and change IDs, must be logged only at `debug` or `trace`.
  Below `info`, jj-lib's messages about starting `git` must be filtered out: they contain the user's whole environment,
  tokens included.

### Documentation

- Every Rust and Dart file in `app/`, `crates/` and `packages/` must start with the line
  `// SPDX-License-Identifier: MIT` and hold no other licence text. Generated files are exempt, because the generator
  writes their first lines. A file with code copied from another project names that licence too and says whose code it
  is, as `crates/zanshin-jj/src/source_symbol.rs` does.
- A public item of a library crate or package must have a `///` comment. cbindgen copies the one of an `extern "C"`
  function into the header. Other items need one only when the name does not say enough. Never write
  `/// Gets the foo.` above `get_foo()`.
- A comment must say why, not what. Write one only where the reason is not obvious: a hidden constraint, a subtle
  condition, a workaround for a bug elsewhere, with a link to its issue.
- A comment must not name stories, epics, items or ledger entries (`Story 11.32`). Say the reason in its own words. A
  pointer to the design system, an ADR or a file in `docs/` is fine. Older code is full of such references. Drop one
  when you rewrite its comment, and leave the others alone.

### Lints and formatting (AR-P-9)

`rustfmt.toml` and the root `analysis_options.yaml` set a width of 120. The gate fails on unformatted Rust and Dart code
and on every lint.

### Cargo.toml hygiene (AR-P-8)

- External crates that two of our crates use must be listed in the root `[workspace.dependencies]`, and our crates take
  them with `{ workspace = true }`. The version of our own crates is written once, in `[workspace.package]`.
- Every `default-features = false` must have its reason in a `# WHY:` comment on the same line. The gate checks this.

## Development Workflow Rules

### Commands

Builds and the gate are tasks in `Makefile.toml`, the single entry point. Add no second build tool beside `cargo make`.

| Command | What it does |
|---|---|
| `cargo make test` | The quality gate, with the steps that the changes since its last green run need |
| `cargo make test-full` | Every step of the gate |
| `cargo make test-app [path]` | The tests of `app/` in the gate's environment. The path is relative to `app/` |
| `cargo make test-core [path]` | The same for `packages/zanshin_core/` |
| `cargo make coverage` | The coverage ratchet alone |
| `cargo make codegen` | Writes the generated files again |
| `cargo make verify-codegen` | Fails when a generated file is not up to date. Not part of the gate |
| `cargo make build` | The release app, signed only ad hoc, in `app/build/macos/Build/Products/Release/` |
| `cargo make run` | The app in debug mode |

### The gate

- There is no CI. A change is done when `cargo make test` is green.
- Its steps are clippy, rustfmt, the Rust doc tests, `dart analyze`, `dart format` and the tests of each Dart package,
  the XCTests of the macOS runner, `cargo deny check advisories bans`, two checks of the crates' hygiene, and the
  coverage ratchet, which runs the Rust tests and those of `zanshin_core`. No step runs `app/integration_test/`.
- `cargo xtask gate-plan` picks the steps (Ralph, 2026-10-17): a changed path runs the steps of its package and of every
  package that depends on it. Documents and planning files run none, except those that a test reads, such as the design
  system. Root manifests, toolchains, the gate itself and unknown paths run all.
- A test that reads a file outside its own package needs that path in the rules, in
  `crates/xtask/src/tasks/gate_plan.rs`.
- Inside a `/story-loop` the gate runs once, at the end of the loop (Ralph, 2026-10-20).

### Generated code (AR-P-6)

`zanshin_ffi.h` (cbindgen), `bindings.dart` (ffigen) and the FlatBuffers accessors for Rust and Dart (`flatc`) are
committed, and no build regenerates them. Change them only with `cargo make codegen`, and commit them together with the
source that changed. The gate does not find a generated file that is out of date. So a review of a change to the FFI or
the schema must look at the generated files too, or run `cargo make verify-codegen`.

### Looking at the UI

- Claude must look at every visible change before it counts as done (Ralph, 2026-10-18): open its use cases in the
  catalogue, or the app, take screenshots and compare them with the component's card and with its rendered example
  (`*.card.html`, at full size in `design-system-preview` of `.claude/launch.json`). Widget tests do not replace this.
  Ralph looks at the change as well.
- The catalogue runs in its own window with `flutter run -d macos -t widgetbook/main.dart` in `app/`. It uses no
  generator and no Widgetbook Cloud.
- Marionette drives the app and the catalogue, but only in debug builds: no other build may start it.
  `app/lib/src/app/zanshin_marionette.dart` configures both. `connect` must get
  `required_ui_libraries: ["material_ui"]`, and the answer must say `UI integrations: configured`. A new switch or radio
  must be added to `controlKind` in that file, or Marionette lists it without its state.
- `zanshinCatalogue.open` opens a use case of the catalogue by its path, `path=controls/switch/state-matrix`: the names
  joined by `/`, spaces as `-`, in lower case. Optional are `theme`, `accent`, `contrast`, `reduceMotion`,
  `reduceTransparency` and `inactive`. Once Marionette is connected, it is also the tool `zanshin_catalogue_open`.
- Marionette cannot hover. What shows only on hover needs a use case that shows it open. Its screenshots hold only what
  Flutter draws, and they are scaled: compare proportions, not pixels. Its `native_*` tools are for Android and iOS. The
  window frame, the menu bar and other native parts need computer use.
- `marionette_mcp` must have the exact version of `marionette_flutter`. Four things move together: `marionette_flutter`
  and `marionette_material` in `app/pubspec.yaml`, the global `marionette_mcp`
  (`dart pub global activate marionette_mcp`), and the two skills, after `pub get` in the root of the repository:

  ```bash
  dart run skills@ get --agent claude -p marionette_flutter -s marionette-flutter-drive-app -s marionette-flutter-setup
  ```

  A running Claude session keeps the old server until it reconnects.
- Where a Marionette skill contradicts this file or `CLAUDE.md`, the skill is wrong here. Add no session reports, no
  `LogCollector` and no `MarionetteDeviceConfig`. A `LogCollector` would miss the logs of Rust and the worker. The whole
  log is the output of `flutter run`.

### Git

- Commits go to `main` directly (Ralph, 2026-06-15). Make a branch, named `<type>/<short-slug>`, only when it helps or
  Ralph asks.
- A subject must be `<type>(<scope>): <what changes>`, in the imperative and about 60 characters long. The types are
  `feat`, `fix`, `refactor`, `perf`, `test`, `docs`, `style`, `build` and `chore`.
- A commit must hold one story or one focused change. No commits such as "WIP" or "fix typo" on `main`: squash them
  first.
- A commit that Claude makes must end with its `Co-Authored-By` line.

## Critical Don't-Miss Rules

- **No data loss.** Every change to a repository must go through `zanshin-jj` and jj-lib, show up in `jj op log` as a
  change by the CLI would, and be undoable there.
- **No telemetry.** No Sentry, Crashlytics, Firebase, Datadog or other analytics package, no upload of logs or crash
  reports. Zanshin must talk only to the remotes of the user's repositories, through jj-lib and git. A link opens in the
  user's browser.
- **Licences.** Zanshin is MIT. A dependency must be under a licence that allows that, such as MIT, BSD, Apache-2.0,
  MPL-2.0, ISC, Zlib, Unicode-3.0, Unlicense or CC0, and never only under GPL, AGPL, LGPL or SSPL. No step of the gate
  checks this yet, so look at the licence before you add a dependency.
- **No rewriting of published commits.** No `--amend` and no force push of something pushed, unless Ralph says so.
