# Deferred Work

_Items raised during code reviews that are real but intentionally not actioned now. Each entry links back to the originating review and includes a one-line reason for deferral._

## Deferred from: code review of 1-1-initialize-cargo-workspace-and-create-empty-crate-skeletons (2026-05-17)

- **No `[profile.release]` / `[profile.dev]` customization (LTO, codegen-units, strip)** [`Cargo.toml`] — release-phase optimization.

## Deferred from: code review of 1-2-initialize-flutter-macos-package-with-dart-hooks-wiring (2026-05-17)

- **`crates/zanshin-ffi/rust-toolchain.toml` symlink fragility** [`crates/zanshin-ffi/rust-toolchain.toml`] — symlink-on-Windows, broken-symlink, `cargo package` dereference behaviour all hypothetical for the macOS-only WIP scope; revisit if CI matrix expands or `cargo package` workflow lands.

## Deferred from: code review of 1-4-author-makefile-toml-with-build-test-codegen-targets (2026-05-17)

- **`cwd = "app"` is relative — breaks under `cargo make --makefile /abs/path X` from non-repo-root CWD** [`Makefile.toml:51,59,65,99,...`] — Ralph's normal workflow runs from repo root where this resolves correctly. Cross-invocation from arbitrary CWD is an edge case; anchor to `${CARGO_MAKE_WORKSPACE_WORKING_DIRECTORY}` later if it becomes a real workflow.

## Deferred from: code review of 1-5-configure-cbindgen-and-ffigen-with-committed-outputs (2026-05-17)

- **No `catch_unwind` wrapper on `extern "C" fn zanshin_ffi_version()`** [`crates/zanshin-ffi/src/lib.rs`] — Placeholder body is panic-free (single `c"..."` literal). Epic 3 / Story 3.1 owns the envelope + panic-catch infrastructure (`handle.rs` panic-catch wrapper).
- **No automated consistency check for `ffigen.yaml asset-id` ↔ `bindings.dart @DefaultAsset` ↔ `build.dart assetName` ↔ `pubspec.yaml name`** [`app/ffigen.yaml`, `app/lib/src/ffi/bindings.dart`, `app/hook/build.dart`, `app/pubspec.yaml`] — All four agree today (verified manually during review). An automated cross-check (e.g., a `cargo make` task or a Dart test) could land later if drift becomes a recurring problem.

## Deferred from: code review of 2-3-implement-repo-rs-open-init-clone (2026-06-14)

- **`open()` pre-check masks permission/IO errors as `PathNotFound` and mislabels a file-path or `.jj`-as-file as `NotARepo`** [`crates/zanshin-jj/src/repo.rs:64-70`] — `exists()`/`is_dir()` map IO errors to `false`, so the ACs as written are met; tighten the error taxonomy when the FFI error-code mapping lands (Epic 3).
- **Happy-path clone test asserts only `is_ok()` + re-open — no cloned-content/ref assertion; depends on `git` ≥ 2.28 on PATH** [`crates/zanshin-jj/tests/repo.rs:138-161`] — strengthen the assertion (verify a fetched ref/commit) when the working-copy update lands (Epic 6 Story 6.4a).
- **Untested clone/init boundaries: empty url, `file://` to missing/non-git dir, init/clone into already-initialized or missing-parent dir** [`crates/zanshin-jj/src/repo.rs:90-185`] — error classification for these is unverified; the AC-13 mandatory invalid-URL path is covered.
- **`copy_dir_all` test helper ignores symlinks and file permissions** [`crates/zanshin-jj/tests/repo.rs`] — latent; only bites if a fixture ever contains a symlink inside `.jj/`.

## Deferred from: code review of 3-0-adopt-flatbuffers-ffi-transport (2026-06-15)

- **`verify-codegen` is single-file-hardcoded while codegen is glob-driven** [`Makefile.toml`] — generation loops `for fbs in schemas/*.fbs`, but `verify-codegen` only drift-checks `envelope_generated.rs` + `envelope_zanshin.ffi_generated.dart`. A second schema's generated files won't be drift-checked. Deferred: the `verify-codegen` gate is itself WIP-deferred; only bites when `graph.fbs`/`diff.fbs` land — generalise `verify-codegen` to glob then.
- **`max_width` doc/config divergence** [`rustfmt.toml`] — `project-context.md` states `max_width = 100`, but `rustfmt.toml` has long set `120` (pre-existing; not changed by this story). Deferred, pre-existing: reconcile the authoritative value (doc vs. config) separately.

## Deferred from: code review of 3-1-ffi-core-envelope-error-codes-panic-catch (2026-06-15)

- **`FlatBuffers` verifier does not enforce the `ok==false ⇒ error present` invariant** [`schemas/envelope.fbs`, `crates/zanshin-ffi/src/envelope_generated.rs`] — `code`/`context` and the `error` table are all non-`required`, so `root_with_opts::<Envelope>` passes a malformed error envelope with `ok==false` and `error==None`; the Dart-side `env.error() == None`-on-failure case is then an unhandled path. Deferred, pre-existing: this is a 3-0 schema defense-in-depth gap, not a 3-1 defect — the 3-1 builders always populate `error` on the error path. Revisit when the schema is next touched (mark `error` required for the `ok==false` shape, or add a reader-side guard).

## Deferred from: code review of 3-2-handle-module-ffi-strings-zanshin-ffi-version (2026-06-15)

- **`build.rs` git-SHA stamp goes stale under git worktrees / shallow clones** [`crates/zanshin-ffi/build.rs:20`] — `cargo:rerun-if-changed=../../.git/logs/HEAD` assumes `.git` is a directory two levels up. In a linked worktree (or submodule) `.git` is a *file* and the reflog lives under the common dir; shallow/fresh clones may lack `.git/logs/HEAD`. In both cases the rerun trigger watches a nonexistent path, so the SHA stamp never refreshes when HEAD moves. The spec Dev Notes consciously chose simplicity ("do not over-engineer ref-walking"; a stale stamp "is fine for a build-stamp"). Low-impact (cosmetic build-stamp in WIP). A robust fix derives the path via `git rev-parse --git-path logs/HEAD`. Revisit at release phase or if a worktree workflow is adopted.
- **`build.rs` embeds an unrelated parent-repo SHA instead of `unknown`** [`crates/zanshin-ffi/build.rs:5`] — when the source tree has no own `.git` but sits inside another git checkout, `git rev-parse HEAD` succeeds against the enclosing repo, so a source-tarball-in-a-repo build stamps the wrong SHA rather than the intended `unknown`. Contrived; low impact for a WIP build-stamp.

## Deferred from: code review of 3-3-tracing-init-with-rotating-file-sink (2026-06-15)

- **One invalid directive discards the whole `ZANSHIN_LOG`, silently downgrading to `info`** [`crates/zanshin-ffi/src/tracing_init.rs:67`] — `EnvFilter::try_new` is all-or-nothing, so `info,foo=bogus` silently falls back to bare `info`. AC-3.7 only specifies the fully-unparseable case; partial directives are unspecified. `parse_lossy` would preserve valid directives but adds per-directive stderr (worsens the release-stderr decision item). Deferred: hardening beyond AC-3.7.
- **`try_init()` `Err` (foreign global subscriber already installed) is silently swallowed** [`crates/zanshin-ffi/src/tracing_init.rs:52-56`] — `let _ =` is the mandated idempotency pattern (AC-1.3) for the self-double-call case, but if another component sets a global subscriber first, Zanshin's file sink is never installed and there's no signal. Hardening: `eprintln!`-once on `Err` in debug. Deferred: low / unlikely in the single-cdylib worker isolate.
- **Post-init runtime durability — rollover-into-deleted-dir / disk-full silently drop logs** [`crates/zanshin-ffi/src/tracing_init.rs:45`] — UTC midnight rollover into a deleted dir, an unmounted volume, or a full disk silently drops subsequent lines, and `tracing-appender` `eprintln!`s on rollover failure (another release-stderr path). No `tracing::*` call sites exist yet (infra-only). Ties to the deferred size/age-cap supportability hardening.
- **Global-init path untested by design** [`crates/zanshin-ffi/src/tracing_init.rs:84-172`] — tests use scoped subscribers only (AC-8.17) and skip the optional global smoke (T3.4), which is exactly why the two HIGH findings weren't caught at test time. The Patch-1 regression test (unwritable-dir no-panic) partially closes this; a fuller global/FS integration test stays deferred per AC-8.17/T3.4.

## Deferred from: architecture discussion — logging sink (2026-06-18, Winston)

- **OSLog sink via `tracing-oslog` not adopted in WIP** [`crates/zanshin-ffi/src/tracing_init.rs`] — A colleague suggested macOS Unified Logging (`oslog` / `tracing-oslog`). It is the macOS-idiomatic sink (Console.app + `log stream`, subsystem filtering) and composes as an *additional* `tracing` layer without touching any call site or the FFI — `zanshin_log` and every `tracing::*` site are sink-agnostic. Deferred to release-phase supportability hardening (alongside the size/age-cap rotation) for three reasons: (1) the plain `~/Library/Logs/Zanshin/*.log` file is far easier for a user to attach to a bug report than an OSLog `.logarchive`/sysdiagnose export; (2) `log show` drops `info`/`debug` by default (memory-only unless `sudo log config … persist` is set), so OSLog is a poor *sole* sink for after-the-fact diagnostics; (3) OSLog does not write to stderr, so it would not surface in the `flutter run`/IDE console — the current debug stderr layer does (verified 2026-06-18: `flutter run` forwards the app's native stderr to the IDE console). Its strongest future payoff is `zanshin-mcp`: OSLog is a clean non-stdio sink that satisfies AR-P-5-MCP natively. Revisit at release as an *added* layer (keep the file as source of truth), verify the crate against the pinned Rust toolchain + current macOS, and record an ADR (touches AR-P-5). Crate: `tracing-oslog` (@Absolucy, permissive zlib/MIT-style license).

- **Console log layer is UNCONDITIONAL during WIP dev — re-gate before ship** [`crates/zanshin-ffi/src/tracing_init.rs`, `crates/zanshin-ffi/Cargo.toml`] — Root cause of the "I see no logs" saga (2026-06-18): the cdylib is built in the `release` profile even under `flutter run`, so the old `cfg!(debug_assertions)`-gated stderr layer was compiled out. Fix made the console (stderr) layer **always on at `trace`** and **removed `release_max_level_info`** so `debug`/`trace` compile in — `flutter run` forwards native stderr, so this is the live dev view (Dart logs arrive via `zanshin_log` too). This DEVIATES from AR-P-5 ("no console output in release builds"): a shipped, Finder-launched app would also emit to stderr (→ Console.app/unified log), and `debug`/`trace` now ship. **Before release:** gate the console layer behind an env var (e.g. presence of `ZANSHIN_LOG`, or a dedicated `ZANSHIN_CONSOLE`), reinstate the `info`-default discipline for the shipped app, and reconsider re-adding `release_max_level_info`. Deferred per Ralph (2026-06-18): during development he does not want to wonder why no logs appear, so console stays unconditional for now.

- **✅ DECIDED 2026-06-21 — App Sandbox DISABLED (ship unsandboxed).** `com.apple.security.app-sandbox` set to `<false/>` in BOTH `app/macos/Runner/DebugProfile.entitlements` and `Release.entitlements`. The analysis below was already pointing here; Ralph made the call. Consequence: `$HOME` is the real home, so the tracing file sink + the diagnostics `log_path` (Story 3.8) now use the literal `~/Library/Logs/Zanshin/` — which **matches** AR-P-5 / PRD / epics / project-context, so **no planning-doc edits are needed**. The now-orphaned `~/Library/Containers/de.dasralph.zanshin/` may be deleted. Hardened Runtime (required for notarization) stays a separate release-phase concern, unaffected by this flip.

  **Original analysis (kept for the record):** App-Sandbox vs. log path + repo filesystem access [`app/macos/Runner/*.entitlements`, `crates/zanshin-ffi/src/tracing_init.rs`] — The Flutter macOS template enables `com.apple.security.app-sandbox`, which redirects `$HOME`, so the log file lands at `~/Library/Containers/de.dasralph.zanshin/Data/Library/Logs/Zanshin/` rather than the `~/Library/Logs/Zanshin/` named in AR-P-5 (verified 2026-06-18). This is correct sandbox behaviour, not a bug. The sandbox is **mandatory for App Store** distribution but **optional for direct distribution** (Developer ID + notarization — Zanshin's planned GitHub Releases / Sparkle path). For a jj/git GUI that must open arbitrary repos anywhere on disk, the sandbox is a significant constraint (needs `files.user-selected.read-write` + security-scoped bookmarks); the likely outcome is **shipping unsandboxed via Developer ID**, after which `~/Library/Logs/Zanshin/` is literal and AR-P-5 needs no change. Decide sandbox yes/no at release; if it stays on, update AR-P-5's path wording to the container location. Logging is only one symptom — the real driver is repo filesystem access.
  - **Mac App Store is effectively ruled out — decisive blocker is `zanshin-mcp` (verified 2026-06-18).** MAS *requires* the sandbox, and a sandboxed MAS app (a) cannot install a CLI into the user's `PATH` and (b) cannot have its binaries launched by *other, unrelated* apps — an embedded helper uses the inherited sandbox (`com.apple.security.inherit`) and runs only as a child of the host app, never standalone from Terminal or another process. Zanshin's MCP server is started by external MCP hosts (Claude Desktop & co.) over stdio and discovered via PATH/config, which is fundamentally incompatible with that model. Secondary frictions: arbitrary-repo access is limited to user-selected paths + security-scoped bookmarks; `jj-lib`'s git backend may shell out to the `git` CLI for some ops (fetch/push), which the sandbox blocks; Watchman (external binary) likewise (degrades gracefully). Net: the "sandbox yes/no" question collapses to **ship unsandboxed via Developer ID + notarization (GitHub Releases / Sparkle)** — the already-planned path. Consistent with most serious git GUIs (Tower, Fork, Sourcetree, GitHub Desktop) all distributing direct, not via MAS. A reduced MAS variant *without* MCP is theoretically possible but not worth the double maintenance for a solo project.

## Resolved during forensic investigation — log path & test isolation (2026-06-21)

- **✅ FIXED — test-isolation leak: the test suites wrote into the developer's real `~/Library/Logs/Zanshin`** [`Makefile.toml` `[tasks.test-flutter]` / `[tasks.test-cargo]`, `crates/zanshin-ffi/src/tracing_init.rs`] — `flutter test` boots a real `ZanshinWorker`, whose isolate entry calls `initLogForwarding` → `zanshin_logging_init` → `init_tracing`, which opens the daily file sink. The test suites pinned `JJ_CONFIG`/`GIT_CONFIG_GLOBAL` but **not** `HOME`, and run unsandboxed, so the sink resolved to the dev's real `~/Library/Logs/Zanshin` and accumulated per-run daily files (e.g. `zanshin.log.2026-06-21`, full of `zanshin_worker_test_*` fixture noise — this is what tipped Ralph off). `cargo test` does not trigger tracing init today but was covered defensively. **Fix:** added a `ZANSHIN_LOG_DIR` override to `resolve_log_dir()` (override wins over `$HOME`; empty value = unset) and pointed both test tasks at `${CARGO_MAKE_WORKSPACE_WORKING_DIRECTORY}/target/test-logs` (under the gitignored `target/`). **`HOME`-pinning was rejected** — it would break Flutter's own `$HOME`-based paths (pub cache, SDK config) during `flutter test`. `ZANSHIN_LOG_DIR` is targeted (only the log sink) and doubles as an ops knob (relocate logs without touching `$HOME`). Surfaced by Ralph's observation + a forensic workflow; cross-refs commits 9fa5b96 / d3aa6ae (the 2026-06-18 sandbox-path doc commits).

## Deferred from: story creation of 3-9-dart-worker-isolate-bootstrap (2026-06-21)

- **Rust `zanshin_worker_init` / process-global async event sink → owned by Story 3.6, not stubbed in 3.9** [`crates/zanshin-ffi/` event surface; `_bmad-output/initiative-zanshin/archive-v6/epics.md` §Story 3.6] — The 2026-06-15 re-sequencing note suggested Story 3.9 add a no-op `zanshin_worker_init` Rust stub now to "pin the signature". Dropped at 3.9 story-creation (Ralph, "do it right from the start" — no provisional stubs): you cannot finalize the signature of a `NativeCallable` event contract that Story 3.6 actually designs, so pinning it prematurely is the churn it tries to avoid. **Story 3.9 ships pure-Dart** and reserves only the Dart-side event `ReceivePort`/`SendPort` plumbing (no traffic), so 3.6 adds the producer with zero `ZanshinWorker` restructuring. **Story 3.6 now owns end-to-end:** the event sink, `zanshin_worker_init` (registration entry point), the `NativeCallable.listener` contract, and the Dart event-stream wiring — and must reconcile its JSON-era ACs (`*mut c_char` JSON events, `schema_version`, `progress.v1.schema.json`) to FlatBuffers per ADR-0001 at story-creation time. Recorded in epics.md §3.6.

## Deferred from: code review of 3-9-dart-worker-isolate-bootstrap (2026-06-21)

- **No regression test for the pre-handshake worker-death / handshake-timeout path → build in Story 3.6** [`app/lib/src/worker/isolate.dart` — `ZanshinWorker.start`; `epics.md` §Story 3.6] — The 3.9 review patch made `start()` race the worker's handshake against early death (exit/error) **and** a 10s timeout, so a worker that dies before `bootstrapSP.send` fails fast instead of hanging app boot. The fix is currently UNTESTED: 3.9 has no way to make the worker die before the handshake (the entry always sends it; `initLogForwarding`'s only FFI call is internally `try/catch`'d), so there is no fault-injection hook. **Story 3.6** adds the first worker-side init code that can fail (the event-sink registration / `NativeCallable` wiring), giving a real injection point — add a test there that forces a pre-handshake worker failure and asserts `start()` completes with an error (not a hang) and tears down all five ports. Surfaced by Blind + Concurrency hunters; reconciliation was a `patch` in the 3.9 review.
- **No regression test for kill-on-worker-death → build in Story 3.6** [`app/lib/src/worker/isolate.dart` — `_onWorkerDeath`; `epics.md` §Story 3.6] — The 3.9 review patch made `_onWorkerDeath` call `_isolate.kill(priority: Isolate.immediate)` so a death reported via `addErrorListener` (with `errorsAreFatal:false` the isolate does NOT self-terminate) actually reclaims the isolate and its FFI handles. UNTESTED in 3.9 because no worker code path raises an uncaught *async* error (dispatch is synchronous and fully `try/catch`-wrapped). **Story 3.6**'s future-spawning event sink is the first path that can, so add a test there that forces an uncaught async worker error and asserts (a) pending commands fail and (b) the isolate is no longer alive afterwards. Surfaced by Blind + Concurrency hunters; reconciliation was a `patch` in the 3.9 review.

## Deferred from: ADR-0002 / Story 3.11 — repo-state model (2026-06-22)

_NOT "adapt existing code" items — the shipped code already conforms to ADR-0002 (Story 3.11 AC-5, `cargo make test` green; no rip-out). These are forward-tracked **story-authoring** tasks for when their epic is reached, so the now-settled model isn't re-litigated or forgotten._

- **RESOLVED (2026-08-23) — Epic 4 graph stories 4.3 / 4.4 / 4.6 need a create-story REWRITE: materialized lane cache → lazy revset stream** [`_bmad-output/initiative-zanshin/archive-v6/epics.md` §Story 4.3/4.4/4.6; `crates/zanshin-graph/`] — ADR-0002 AC-4 (resolved 2026-06-22) decided the commit graph is a **lazy revset stream** (`stream_graph` + `TopoGroupedGraph`, GG model), **no materialized lane cache**: a spike measured the full 10k graph derive at ~3.1 ms and the first render page at ~27 µs (Story 3.11 Dev Agent Record), so re-deriving on op-id advance is trivially cheap and a held cache buys nothing. The epics 4.3 user-story + body ACs (`LaneCache::build`/`rebuild` on open/op_heads, the `cache.rs` materialized structure, 4.4 `render_slice` over a held `Vec`, 4.6 watcher→rebuild+close graph handle) still describe the **superseded** materialized-cache model — flagged in the 4.3 note + the `project-context.md` `overrides:` entry, but NOT yet rewritten. **Follow-up (at Epic 4 create-story):** re-author 4.3 (`cache.rs` → stream/cursor — DONE), 4.4 (`slice.rs` → delivered as collect-all, not a page — DONE), 4.6 (FFI → re-derive on op-id advance; no long-lived graph handle to rebuild/close; no `start`/`count` scalars — the 4.4 API has none); confirm lane-number/color assignment adds only O(1)/node on top of the ~3.1 ms walk. Re-runnable spike: `bench_graph_*` in `crates/zanshin-jj/src/repo.rs` (needs the `large-10k` fixture). **4.3 DELIVERED (2026-08-22)** as the lazy stream: `zanshin_jj::Repo::walk_graph` (`crates/zanshin-jj/src/graph.rs`) + `zanshin_graph::stream_lanes` (`crates/zanshin-graph/src/stream.rs`, not `cache.rs`); `zanshin-graph` now depends on `zanshin-jj`. **4.4 DELIVERED (2026-08-23)** as `zanshin_graph::collect_lanes` (`crates/zanshin-graph/src/slice.rs`): a collecting sink over `stream_lanes`, no paging (`start`/`count`/`limit`/`reversed`), no `LaneCache`/`render_slice`, `Vec<Row>` return; CLI `--limit`/`--reversed` deliberately not passed through (paging/presentation knobs, dropped with windowing — revisit when windowing returns; rationale in `spec-4-4-return-all-lanes-for-revset-api.md` Design Notes). **4.6 DELIVERED (2026-08-23)** as ONE extern fn `zanshin_graph_slice(handle, revset, prioritize)` (`crates/zanshin-ffi/src/graph.rs`) over `collect_lanes`: no graph handle, no `_build`/`_close`/rebuild, no `start`/`count`; the worker does NOT auto-re-derive on `OpHeadsChangedEvent` — the UI re-requests (backend exposes, UI decides). The 4.4-deferred re-derive-after-external-op test now exists at the FFI surface (`crates/zanshin-ffi/tests/graph_ffi.rs::graph_slice_rederives_from_head_so_an_external_commit_appears_on_the_next_call`) via the new jj-lib write helper `test_helpers::add_commit_off_root` (moved from `crates/zanshin-jj/tests/graph.rs`; `test-helpers` is a test-only tool crate like `xtask`, FR-JJ-16 ACL unaffected — `# WHY:` in its `Cargo.toml`). All three Epic-4 rewrites are closed.

- **Multi-repo / project-overview backend has no story yet (the epics are single-repo)** [`_bmad-output/initiative-zanshin/archive-v6/epics.md` (Epic 3); `app/lib/src/worker/`; `crates/zanshin-ffi/` watcher surface] — ADR-0002 § Multi-repo + Story 3.11 AC-6 settled the **model**: the app holds **0..N** handles, and the SourceTree-style overview is **tiered** — *registered* (path only) → *summary* (stateless re-resolve, **no** warm handle, refreshed by that project's op-heads watcher; ~1 ms @ 10k) → *active* (warm handle); **one op-heads watcher per observed project**; watcher events carry a **repo/handle correlation id** on the event port. The worker (Story 3.9) already supports N handles (the Model-A `handleId → pointer` table), but the existing stories are single-repo: 3.4a/3.4b open+read one repo, and the watcher (3.5/3.6) is framed per a single `zanshin_repo_open`. **Gap:** no story covers (a) per-project op-heads watchers with a correlation id, (b) the stateless overview-summary query (cheap re-resolve per row, not a warm handle), or (c) the tiered registered/summary/active lifecycle. **Follow-up:** author a "multi-repo session / project overview" backend story **after** the read path (Epic 2 / 3.4b) and the watcher (3.5/3.6) land — it builds on both. The Flutter overview UI is Ralph's separate scope; this story is the backend it calls.

## Deferred from: code review of 2-5-implement-revset-rs-revset-resolution (2026-06-23)

- **rustfmt `max_width` doc drift: docs say 100, the actual config is 120** [`rustfmt.toml:6` vs `_bmad-output/project-context.md:91,389` + story-spec prose] — `project-context.md` (Language-Specific Rules + Linter enforcement) and Story 2.5's own "Hard rules" repeatedly state `rustfmt max_width = 100`, but the committed `rustfmt.toml` sets `max_width = 120`. Surfaced when a Blind-Hunter "fmt violation on the `use` line" finding was correctly dismissed (the 107-char line is within the real 120 budget; `cargo fmt --check` exits 0). Not a Story 2.5 code issue — the code is fmt-clean. **Follow-up:** reconcile the docs to 120 (or, if 100 is the intended bar, change `rustfmt.toml` and reformat) so future stories/reviews stop citing the wrong number. Surfaced by Blind Hunter; confirmed by adversarial verification + direct read of `rustfmt.toml`.

## Deferred from: code review of stories 2.6 + 3.4b (change slice) (2026-06-23)

- **Oracle-backed real Conflicted-commit test for `get_change`'s `has_conflict()`/`tree().conflicts()` branch** [`crates/zanshin-jj/tests/change.rs`; `crates/zanshin-jj/src/change.rs:180-189`] — the integration suite covers only `ConflictState::Clean`; the real conflict branch (path collection, dropped per-path `_value`, non-UTF-8 `as_internal_file_string` path) is never exercised against jj-lib. This is a **sanctioned escape-hatch** (Story 2.6 spec line 402): programmatic jj-lib conflict construction is impractical without private tree-merge APIs, so the Conflicted→FlatBuffers mapping is covered synthetically at the FFI builder (`crates/zanshin-ffi/src/change.rs` `#[cfg(test)]`) + Dart decode (`app/test/ffi/change_test.dart`). **Follow-up:** if a practical jj-lib conflict-construction helper appears (e.g. via a future write-side story / Epic 6), add an oracle-backed conflicted-commit test asserting the expected path set. Surfaced by Edge + Acceptance + Test-quality lenses; verified.
- **Empty author/committer signature (`name`/`email` == "") round-trip never asserted** [`crates/zanshin-jj/tests/change.rs`; `app/test/ffi/change_test.dart`] — `Signature`'s doc explicitly warns "jj allows empty name/email — do not assume non-empty", but every test uses non-empty user identities, and the wire schema's nullable strings collapse `null`/`""` to `""` via `?? ''` in the Dart decoder. No correctness risk (the builder always calls `create_string`, so `""` round-trips deterministically) — only a missing boundary test for the value the doc flags. **Follow-up:** add a builder/decoder test with `name=""`/`email=""` asserting the round-trip yields `""`. Surfaced by Edge-case Hunter; verified as nit (no code defect).
- **`ConflictState.fromValue` (and the pre-existing `ChangeKind`/`PayloadTypeId` enums) throw raw `StateError` on an out-of-range scalar-enum byte** [`app/lib/src/ffi/change.dart`; `app/lib/src/ffi/envelope_zanshin.ffi_generated.dart` (generated)] — the union-discriminant path is hardened to `ffi.unknown`, but a corrupt/forward-version scalar-enum byte (e.g. `2`/`-1` on the `: byte` enum) surfaces a raw `StateError` from the generated `fromValue` getter before the decoder's exhaustive switch. **Pre-existing, consistent-by-design**: identical to the shipped `status` slice (`ChangeKind`), unreachable in-process (Rust only writes 0/1 across the in-process FFI boundary), and the getter is committed generated code (regen-only, can't be hand-edited). **Follow-up (only if a project-wide policy is wanted):** wrap scalar-enum reads to map out-of-range bytes to `ffi.unknown` uniformly across all decoders, or document the accept-and-fail-fast behaviour. Surfaced by Edge-case Hunter; verified as low-value consistency nit on an unreachable path.

## Deferred from: code review of stories 2.7 + 3.4b (op_log slice) (2026-06-24)

- **Real-repo multi-parent (DAG fork) `parent_ids` extraction never exercised** [`crates/zanshin-jj/tests/op_log.rs`; `crates/zanshin-jj/src/op_log.rs:93`] — the integration suite (tiny-3-commits + fresh-init) only ever observes a **linear** op log; the real `op_walk` path that yields a `parent_ids.len() > 1` vector from a genuinely forked op-store is exercised **only** by synthetic data (ffi `#[cfg(test)]` `make_op` + Dart decode-contract buffers). **Sanctioned escape-hatch** (Story 2.7 note 15 / test-recipe item 9): a forked op-store is impractical to fixture deterministically, so the multi-parent mapping is covered synthetically. **Follow-up:** if a cheap forked-op fixture appears (e.g. two concurrent ops on tiny-3-commits, or a future write-side story), add one integration test asserting a real op's `parent_ids.len() > 1`. Surfaced by Test-coverage lens; verified as nit (no code defect; commit message does not overclaim).

## Deferred from: code review of 3-4b-zanshin-bookmarks-ffi-wrapper (2026-06-25)

- **Remote-kind bookmark entry never crosses the live FFI/worker boundary end-to-end** [`crates/zanshin-ffi/tests/bookmarks_ffi.rs`] — every live `zanshin_bookmarks` round-trip in the suite is either empty (tiny / fresh-init) or all-`Local` (medium = 29 local; committed fixtures have ZERO remotes), so no `BookmarkKind::Remote` entry is ever serialized in Rust, sent through the real cdylib, and decoded in Dart. **Deferred — architectural blocker (Ralph's call 2026-06-25):** the clean fix (construct a local+tracked-remote pair in the FFI test, mirroring zanshin-jj's `setup_with_remote_bookmarks`) requires importing `jj_lib` into `zanshin-ffi` or `test-helpers`, violating the project invariant "`zanshin-jj` is the ONLY crate that imports `jj_lib`" (project-context.md); the only other route is a new committed remote-bearing fixture (a separate, reviewed `gen-fixture` change). The `Remote` arm is already covered piecewise: zanshin-jj integration test (`bookmarks_local_and_remote_tracking_yields_two_entries`), the zanshin-ffi builder unit test (`bookmarks_to_envelope_roundtrips_both_kinds`, both arms with field equality), and the Dart synthetic decode-contract test (`RemoteBookmark('origin')`). **Follow-up:** reopen only if (a) a future write-side story / Epic 6 makes jj_lib legitimately available to the FFI test layer, or (b) a small remote-bearing fixture is added. Surfaced by Edge-case Hunter; severity LOW.

## Deferred from: code review of 2-12-implement-convert-rs-colocated-git-jj-conversion (2026-06-27)

_bmad-code-review (ultracode multi-agent: 9 layers → dedup → per-finding adversarial verify → synthesis, 71 agents). ZERO production correctness/data-loss defects; the no-data-loss invariant (rollback only `.jj/`, `.git/` never written destructively, no working-copy I/O) and the fast gate (`cargo fmt` / `clippy -D warnings` / `cargo test -p zanshin-jj -p zanshin-ffi`) were independently re-verified clean. The items below are real-but-low / approved-default / convention-consistent — not now-blocking._

- **Best-effort rollback can leave a partial `.jj/` → `AlreadyJjRepo` misclassification (blocks retry); doc over-states unconditional rollback** [`crates/zanshin-jj/src/convert.rs:45` (swallowed `remove_dir_all` Result) ↔ `crates/zanshin-jj/src/detect.rs:64`] — `let _ = std::fs::remove_dir_all(path.join(".jj"))` discards the rollback Result; if rollback itself fails (EACCES / held lock) the partial `.jj/` survives, the caller still gets `ConvertFailed`, and the *next* `convert_colocated` returns `AlreadyJjRepo` (detect checks `.jj`.is_dir() first) — a retryable state becomes a permanent misclassification, while the `# Errors`/variant doc promises *unconditional* rollback. **Mitigated:** mirrors the repo-wide `Repo::clone` best-effort pattern (`repo.rs:245,247`); no data loss (`.git/` untouched; `rm -rf .jj` recovers); `init_external_git` already self-cleans `.jj/` on its own failure, so this only bites a rollback-of-a-rollback. **Follow-up (optional):** soften the doc to "best-effort rollback", or — if a retry-blocking signal is wanted — enrich the `ConvertFailed` reason when `remove_dir_all` itself errs (diverges from the `Repo::clone` convention). Surfaced by Blind + Edge + Safety; both verify lenses confirmed (one argued dismiss as established convention).

- **Post-import failure leaves additive `refs/jj/keep/*` markers in `.git/` (rollback removes only `.jj/`)** [`crates/zanshin-jj/src/convert.rs:45` vs the `import_refs`/`import_head` steps] — `import_refs`/`import_head` write `refs/jj/keep/*` GC-keep markers into the on-disk `.git/` store; if a later step fails, convert's rollback removes `.jj/` but leaves those refs. **Benign:** namespace-isolated in jj's reserved `refs/jj/*`, invisible to `git log`/user refs, self-heals (`recreate_no_gc_refs`) on the next jj op; the user-visible AC-5 guarantee (HEAD SHA + `refs/heads`/`refs/tags` unchanged) holds. **Follow-up (optional):** snapshot `refs/jj/*` before `import_refs` and delete additions in the Err arm, or add a post-import-failure test asserting `.git/refs/jj` is empty afterward. Surfaced by Blind Hunter; one verify lens called the residue benign/self-healing (refute), the other confirmed low/defer.

- **Linked git worktree (`.git` is a file) classified `Git`; convert attempts it where the jj CLI refuses** [`crates/zanshin-jj/src/detect.rs:67` → `crates/zanshin-jj/src/convert.rs`] — in a linked worktree `.git` is a gitdir-pointer file, which `detect_repo`'s `.exists()` treats as `Git`, so convert proceeds into `init_external_git` on the shared backing store; the shipping jj CLI explicitly refuses ("Cannot create a colocated jj repo inside a Git worktree", `init.rs` @ v0.42.0 `is_linked_git_worktree`). **Decided:** the OQ4-approved default (let `init_external_git` surface its outcome → `ConvertFailed`, never panic; rollback removes `.jj/`) — no data loss (D3: no working-copy I/O; `.git` opened non-destructively), gated behind future FFI (Story 3.4c). **Follow-up (optional):** a characterization test building a real `git worktree add` dir, asserting `Err(ConvertFailed)` + no leftover `.jj/`; a friendlier CLI-style `NotAGitRepo` refusal would need a gix `is_linked_git_worktree` probe (separate scope). Surfaced by Edge + Safety; verified (one lens re-raised the already-answered OQ4).

- **`.git/ untouched` test scopes refs to `refs/heads`+`refs/tags`** [`crates/zanshin-jj/tests/convert.rs` — `convert_git_repo_does_not_modify_git_dir`] — the before/after ref diff is deliberately narrowed (jj legitimately adds `refs/jj/keep/*`) and uses `rev-parse HEAD` (resolves the symref to a SHA). A hypothetical destructive write to `refs/remotes/*`, `refs/notes/*`, `packed-refs`, or a *symbolic-HEAD repoint* to a same-tip would slip past. **No current defect:** convert is non-destructive by construction (read-only `gix::open`, no `export_refs`) and the fixture has no remotes/notes. **Follow-up (optional, latent if the prod path ever gains a write):** also assert `git symbolic-ref HEAD` unchanged, and assert `refs/remotes/*`/`refs/notes/*` unchanged (or filter `show-ref` to exclude `refs/jj/` and assert full equality). Surfaced by Acceptance + Test-quality; verified.

- **`remote_auto_track_bookmarks` hardcoded `HashMap::new()` ignores user auto-track config** [`crates/zanshin-jj/src/convert.rs` — `import_options` block] — the CLI fills this from `remotes.<name>.auto-track-bookmarks` (`load_git_import_options`); with an empty map, imported remote bookmarks are `New` (untracked) rather than `Tracked`. **No data loss:** untracked remote refs are still imported and pin their commits; the only effect is a user with auto-track configured won't get remote bookmarks auto-tracked at convert time (and matching the CLI would also need the `export_refs` convert deliberately skips). **OQ3-documented default**; current fixtures have no remote bookmarks so the path is untested. **Follow-up (optional):** a one-line doc note near `import_options` duplicating OQ3. Surfaced by jj-api lens; verified.

- **Mutation-sensitive test of the post-init rollback line is not deterministically constructible (was the review's one medium finding)** [`crates/zanshin-jj/src/convert.rs:45`; `crates/zanshin-jj/tests/convert.rs`] — review finding #1 flagged that the empty-`.git` rollback test is self-cleaned by jj-lib's `init_with_factories` `inspect_err` (`workspace.rs:339`) BEFORE convert's own `remove_dir_all(.jj)` runs, so it does not prove the production rollback line (deleting `convert.rs:45` keeps that test green). **Empirical outcome (2026-06-27):** three principled, source-grounded failure injections that occur AFTER a successful `init_external_git` — a `refs/heads/*` pointing at a missing object; a corrupt loose commit object; a `refs/heads/*` pointing at a tree object — ALL leave `convert_colocated` returning `Ok`. jj-lib's git import degrades gracefully: gix silently skips refs whose target object is missing/unreadable during ref listing, and `import_head` no-ops when `head_id()` can't peel. So the rollback line is correct but its load-bearing window (an import / `tx.commit` failure after init) is reachable only via a genuine I/O fault (e.g. a disk error mid-commit), which needs a fault-injection seam in `convert_into` to simulate; a chmod/permission-based test would be flaky and platform-fragile (the project bans flaky tests). **Follow-up (optional):** if a future write-side story adds a fault-injection seam (cf. the deferred 3.9 worker-death items), add a post-init-failure test asserting `Err(ConvertFailed)` + `!.jj exists` that fails iff `convert.rs:45` is removed. NOTE: the detached-HEAD (AC-2/D3a) and AC-7 detect-error coverage gaps from the same review WERE closed with passing tests this round. Surfaced by Test-quality lens; both verify lenses confirmed; reclassified patch→defer after the empirical injection attempts.

## Deferred from: code review of 2-13-implement-external-git-import-conversion-convert-import (2026-06-27)

_bmad-code-review (ultracode multi-agent: 8 finder lenses → dedup [17 raw → 10 unique] → per-finding adversarial verify from 2 diverse lenses, 29 agents). ZERO production data-loss/correctness defects on the primary two-path flow; the no-data-loss invariant (source never destructively written, rollback removes only the destination) and the jj-lib-0.42 API port (`init_external_git`→`import_refs`→`import_head`→guarded `check_out`→materialise) were independently verified faithful to `do_init`'s External branch. 1 decision-needed + 2 test-only patches handled in the story; the two items below are pre-existing/cosmetic._

- **Test 14's `.jj`-only rollback branch (`created_dir==false`) is mutation-insensitive** [`crates/zanshin-jj/tests/convert.rs` (`convert_import_failure_with_pre_existing_dest_removes_jj_only`); `crates/zanshin-jj/src/convert.rs:143-145`] — same root cause as 2.12's deferred "post-init rollback line not deterministically constructible": no source-grounded failure leaves a `.jj/` on disk at the moment our `else { remove_dir_all(.jj) }` runs (jj-lib's `init_with_factories` `inspect_err` self-cleans `.jj/` on init failure, `workspace.rs:339`), so deleting the entire `else` body keeps all convert tests green (proven by mutation). **No current defect / no data loss:** the *dangerous* mutation — rewriting the arm to `remove_dir_all(workspace_path)`, which would wipe a user's pre-existing destination — IS caught by Test 14's second assertion `assert!(dst.exists())`; only the no-op "delete the whole branch" mutation survives, and removing a rollback when there is nothing to roll back is harmless. Already noted in the story Coverage note (spec line 389). **Follow-up (optional):** if a future write-side story adds a fault-injection seam in `import_into`, add a post-init-failure test that pre-creates a stale `dst/.jj` and asserts our `else` branch removes it. Surfaced by Test-quality lens; one verify lens confirmed (mutation experiment), the other dismissed (dangerous mutation already caught by `dst.exists()`).

- **Nested-destination rollback leaves orphaned empty parent directories** [`crates/zanshin-jj/src/convert.rs:137` (`created_dir`), `:142` (`remove_dir_all(workspace_path)`) vs `:236` (`create_dir_all`)] — when `workspace_path` is nested under parents that don't yet exist (e.g. `<tmp>/a/b/workspace`), `create_dir_all` builds the whole chain but the failure rollback removes only the leaf, leaving empty `a/`, `b/` behind. **Cosmetic, no data loss:** source untouched; leftovers are empty dirs the bridge itself created; all jj-lib writes (`.jj/`, working copy) are under the leaf and ARE cleaned. D7 is verbatim-locked to "remove only the destination" and NFR-R-2 says "rollback removes ONLY the destination", so removing parent dirs would arguably over-reach. The bridge's `create_dir_all` is a documented liberalization (D4 step 1) of the CLI's single-level `fs::create_dir` (which errors on a missing parent, never producing an orphan). **Follow-up (optional):** mirror the CLI with single-level `create_dir`, or capture the first-actually-created ancestor and remove down to it on rollback; add a two-level-nested rollback test. Surfaced by Edge-case Hunter; one verify lens confirmed (nit/patch), the other dismissed (correct-by-spec / D7 locked).

## Deferred from: code review of 3-4c-repo-detect-convert-ffi-wrappers-zanshin-repo-detect-convert (2026-06-28)

_bmad-code-review (ultracode multi-agent: 3 prescribed layers [Blind Hunter + Edge Case Hunter + Acceptance Auditor] + 3 domain lenses [Rust-FFI/FlatBuffers, Dart-seam/worker, anti-pattern-compliance] → dedup [15 raw → 14 unique] → per-finding adversarial verify → completeness critic, 24 agents). **ZERO production correctness / memory-safety / data-integrity defects** — all three domain lenses returned clean, no banned anti-pattern triggered, and the FFI ownership + FlatBuffers wire contract + error taxonomy + worker seam were independently verified sound. 4 findings refuted as false-positives. 1 decision-needed + 6 patches handled in the story; the items below are pre-existing/by-design/cosmetic._

- **`decodeRepoDetectEnvelope` + `…Internal` twin is needless API surface — but it is the repo-wide convention** [`packages/zanshin_core/lib/src/ffi/repo_detect_result.dart`] — two public functions forward verbatim to the private `_decodeRepoDetectEnvelope`; the worker uses the `Internal` name, the unit test the non-`Internal` name. **Not a 3.4c defect:** `working_copy_status.dart` / `bookmark.dart` / `remote.dart` all define the identical `decodeXEnvelope` + `decodeXEnvelopeInternal` + `_decodeXEnvelope` trio, and the story explicitly mandated "copy 3.4a verbatim". Collapsing the twin would diverge from the established seam and should be a separate repo-wide refactor. **Follow-up (optional):** if the twin is genuinely unwanted, eliminate it across all FFI decoders in one pass. Surfaced by Blind Hunter; verified confirmed (literal duplication) but reclassified to defer (repo-wide convention, out of scope).

- **`RepoDetect.kind` / `suggested_kind` are non-`(required)` → an absent field silently reads as `Jj`** [`schemas/envelope.fbs` (`table RepoDetect`)] — the wire format does not enforce the conceptually-mandatory `kind`; a truncated/buggy producer omitting it is indistinguishable from a genuine `Jj`. **By-design:** this is inherent FlatBuffers scalar/enum default semantics shared by every enum field in the schema (`ChangeKind`, `ConflictState`, …); the producer is trusted in-repo Rust whose builder always writes `kind`; the schema doc already states "kind is always set". Marking it `(required)` would diverge from the schema-wide convention and change generated code. **Follow-up (optional):** a schema-wide policy decision on `(required)` enums, not a 3.4c change. Surfaced by Blind Hunter; verified true-but-minor (nit).

- **detect performs `detect_repo` then `find_repo_root` from the same path (~3 redundant syscalls)** [`crates/zanshin-ffi/src/repo.rs` (`zanshin_repo_detect`)] — on the `Neither`/`PathNotFound` path, `find_repo_root` re-classifies `start` as its first ancestor, re-running the `try_exists`/`.jj`/`.git` stats already done by `detect_repo`. **By-design:** the cost is one extra level (~3 syscalls), not a doubled traversal; the two-function composition is the documented intentional API split (`detect_repo` = single-dir; `find_repo_root` = walk-up). **Follow-up (optional):** only if a future combined classify+ancestor API lands in `zanshin-jj`. Surfaced by Blind Hunter; verified nit ("leave as-is").

- **`toNativeUtf8()` (malloc) freed with `calloc.free`** [`packages/zanshin_core/lib/src/ffi/repo.dart` (`zanshinRepoDetect` / `zanshinRepoConvert`)] — the path CString is allocated with package:ffi's default `malloc` but freed via `calloc.free`. **Cosmetic, safe:** both `malloc.free` and `calloc.free` delegate to the same C `free`, and `calloc.free` is already the pattern used elsewhere in the same file. **Follow-up (optional):** pass `allocator: calloc` to `toNativeUtf8()` (or use `malloc.free`) for read-at-a-glance clarity. Surfaced by Blind Hunter; verified nit.

- **No null-pointer / invalid-UTF-8 test for the two new extern fns** [`crates/zanshin-ffi/tests/repo_ffi.rs`] — all detect/convert tests pass valid UTF-8 via `cstr(...)`; neither new fn is exercised with a null `*const c_char` or non-UTF-8 bytes, despite the docstrings documenting `ffi.null_pointer` / `ffi.utf8_error`. **Low value:** the shared `cstr_to_string` helper is already unit-tested for both error paths (`ffi_strings.rs`), and the wiring (`cstr_to_string(...)?`) is byte-identical to the already-tested `zanshin_repo_open`; only the trivial one-line wiring is uncovered. **Follow-up (optional):** add `zanshin_repo_detect(null)` / non-UTF-8 tests if per-symbol error-branch coverage is wanted. Surfaced by Blind Hunter; verified nit (regression rationale overstated).

## Deferred from: code review of 3-5-watcher-subsystem-with-notify-debouncer-full (2026-06-28)

_bmad-code-review (ultracode multi-agent: 3 prescribed layers [Blind Hunter + Edge Case Hunter + Acceptance Auditor] + 2 domain lenses [Rust-concurrency/FFI, test-quality] → per-finding adversarial verify by two skeptics [correctness + spec-grounding] → conservative dedup/synthesis, 58 agents). 26 raw → 19 survived → 1 decision-needed + 8 patches + 1 defer + 12 dismissed. **No memory-safety or data-loss defect; the watcher's thread/closure Send+'static-ness, panic-free debouncer thread, channel lifecycle, and drop/stop semantics verified sound.** The item below is upstream/near-impossible on the target platform._

- **Non-UTF8 repo path panics inside notify's `append_path`** [`crates/zanshin-ffi/src/watcher.rs` (`debouncer.watch(...)` in `Watcher::new`) → notify 8.2.0 `fsevent.rs:393` `path.to_str().unwrap()`] — a non-UTF-8 watched path panics inside notify, executed synchronously on the `Watcher::new` **caller** thread (NOT the debouncer background thread), so it does not violate the "never panic on the debouncer thread" rule. **Near-impossible on the target platform:** macOS APFS/HFS+ paths are effectively always valid UTF-8, the jj-managed `.jj/...` segments are ASCII, and `repo_path.canonicalize()` runs first. The project rule forbids `unwrap` on FFI-reachable paths, but this `unwrap` is upstream notify's, not ours. **Follow-up (optional):** pre-validate `repo_path.to_str().is_some()` and return a typed `WatcherError` before calling `watch()`, converting the upstream panic into a typed error. Surfaced by the Rust-concurrency lens; verified nit (caller-thread, target-platform-precluded).

## Deferred from: code review of 3-10-end-to-end-watcher-test-filesystem-mutation-dart-callback (2026-07-04)

- **rawToId-ABA race manifests as a real gate flake under load (first in-the-wild sighting)** [`packages/zanshin_core/test/worker/events_test.dart` (`two repos open — touching one dispatches only its handleId`); race documented under "code review of 3-6" below] — during the 3-10 review's independent `cargo make test` run on a heavily loaded host (44 parallel review agents), this pre-existing 3.6 test failed once: a stray event carried repo B's `handleId` although only repo A was touched. Log evidence matches the documented ABA family: `Worker: event for unknown raw handle 36226958080 — dropped` immediately followed by `Worker: repo opened raw=36226958080 → handleId=0` — a freed `RepoSession` allocation address was reused by a new open while a stale event was still queued in the worker isolate's message queue. 6/6 green re-running the same file on an idle machine; a second independent full-gate run followed. NOT caused by the 3-10 diff (the failure precedes `watcher_e2e_test.dart` in the same run; 3-10 is test-only). **Assessment:** the 3-6 acceptance "benign for coalescing-idempotent watcher events" holds for production semantics, but the two-repos isolation *test* asserts exactly what the accepted race violates — under heavy load it is nondeterministic, which collides with the "a test is deterministic or deleted" rule. **Follow-up:** the correlation-id (generation/session-id) redesign is already scheduled for Story 6-4a; pull it forward — or de-flake/rescope the two-repos test — if the flake recurs at normal load. **RESOLVED same day (Ralph, 2026-07-04):** pulled forward during this review — events now carry a process-unique, never-reused `session_id` (allocated in `arm_session_with`, returned in `RepoHandle { handle, session_id }`, demuxed via the worker's `sessionToId` map); a stale event can only be dropped, never misattributed. See the annotated 3-6 entry below.

## Deferred from: story creation of 3-10-end-to-end-watcher-test-filesystem-mutation-dart-callback (2026-07-03)

- **All watcher latency assertions dropped (WIP-rework)** [epics.md § Story 3.10 — the epic's "within 200 ms", "within 500 ms post-remount", "500 ms end-to-end", the 2× retry-on-flake wrapper, and the "250ms exceeds budget" failure-message AC] — the WIP-rework (2026-05-17) demoted these to soft design targets (`prd.md` FR-RX-1/FR-RX-2: "soft design goal … no test-assertion on the latency bound"; `architecture.md:354`). Retries are moot without a bound and would only mask nondeterminism. Story 3.10's E2E watcher tests assert arrival only, via generous deadlock-guard timeouts (10 s Dart / 5 s Rust), never a latency claim. **Follow-up:** release-phase perf-gate enforcement (tracked generally under "Performance assertions — DEFERRED to release phase" in project-context.md) is where a real latency budget + retry policy would be (re)designed, once NFR-P-* stops being a soft target.
- **FR-RX-2 external-edit / Watchman sub-test deferred** [epics.md § Story 3.10; `docs/watchman-setup.md` (does not exist)] — Story 3.10's OQ-1 (recommended default) skips a Watchman-triggered auto-snapshot E2E sub-test: FR-FFI-7 (Watchman detection) is itself deferred, there is no CI (GitHub = code storage only), the mechanism under test is jj+Watchman machinery entirely outside Zanshin's own code, an environment-conditional skip (`@TestOn('mac-with-watchman')`) would violate the project's "a test is deterministic or deleted" rule, and FR-RX-3 origin-equivalence means the direct `op_heads` touch already exercises every Zanshin-owned line of that pathway. The `docs/watchman-setup.md` network-mount documentation AC is deferred alongside it (the doc does not exist in WIP). **Follow-up:** release phase, once FR-FFI-7 Watchman detection lands — add a Watchman-gated external-edit E2E test plus the setup doc together.

## Deferred from: code review of 4-1-lane-assignment-algorithm-lane-rs (2026-08-22)

- **`expect()` in `LaneAssigner::index` / `lane_number` becomes FFI-reachable in Story 4.6** [`crates/zanshin-graph/src/lane.rs` (`fn index(lane: u32) -> usize` / `fn lane_number(index: usize) -> u32`, called from `push` → `place`/`reserve`/`alloc_lane`)] — project-context § Rust forbids `unwrap`/`expect`/`panic!` on library paths reachable from FFI. Not reachable today (zanshin-graph has no extern surface; 4.1 is pure algorithm), and infallible in practice (`usize::try_from(u32)` cannot fail on 64-bit macOS; `u32::try_from(usize)` fails only past 4·10⁹ concurrently active lanes). Once Story 4.6's `zanshin_graph_*` wrapper calls `assign_lanes`/`push`, the rule applies literally. **Follow-up (4.6):** decide keep-with-`catch_unwind`-backstop (documented as infallible) vs. carry lanes as `usize` internally and convert once at the FFI edge; either way no behavior change on any real input. Surfaced by the Acceptance Auditor; verified low. **RESOLVED (Story 4.6, 2026-08-23): keep.** Both conversions are infallible on the supported 64-bit target (`u32`→`usize` cannot fail; `usize`→`u32` needs > 4·10⁹ concurrently open lanes), so the `usize`-internally alternative would only add a conversion at the FFI edge for no reachable failure; `catch_unwind` in `zanshin-ffi` (`internal.panic`) remains the backstop. Decision recorded as a `// WHY:` at the site (`lane.rs` `index`/`lane_number`, comment-only edit); no behavioural change.

## Deferred from: spec-epic-9-followup-e-payload-widenings (2026-09-05)

_The payload-widening run closed all three of its targeted items — `Remote.push_url` (9.5), `FileSearch.skipped` (9.4) and `git_fetch`'s import-stat projection (follow-up C) — and its review pass surfaced exactly one pre-existing item, which needs a product decision rather than an edit._

- **A remote configured with only a `pushurl` and no `url` is dropped from `list_remotes` entirely, where `jj git remote list` still prints it** [`crates/zanshin-jj/src/remotes.rs::remote_urls` / `list_remotes`, since Story 2.9] — the helper ends its fetch read with `let fetch = render(Direction::Fetch)?;`, so a `[remote "x"]` section carrying a `pushurl` but no `url` yields `None` and the build loop skips the row, even though gix resolves `url(Direction::Push)` for it fine. The CLI does the opposite: its `get_url` returns an `Option` and the row is printed with a `"<no URL>"` sentinel standing in for the missing direction (`cli/src/commands/git/remote/list.rs:60-65` @ v0.44.0) — a citation follow-up E's own Code Map already carried as read evidence. **Not caused or worsened by the `push_url` widening** — such a remote was invisible before too; the widening merely made the divergence legible, since the one URL that remote HAS is now the field Zanshin models. A CLI-parity gap under NFR-R-2, exotic in practice (git itself treats a `url`-less remote as unfetchable). **Follow-up:** decide what a row with no fetch URL reports. `Remote.url` is a non-optional `String` at both the Rust and the wire layer, so this is not a mechanical edit — it is either a sentinel value (matching the CLI's rendered text, but inventing data where the codebase's house rule is null-for-absence) or a fourth payload widening to `Option<String>`, and that choice belongs with the UI that would render it.

## Lifted 2026-09-06 under Ralph's rule "Zanshin always behaves like the CLI"

_Ralph's decision of 2026-09-06 (recorded as the anti-pattern "NEVER diverge from the jj CLI's observable behavior" in `project-context.md`): every on-disk, repo-side or payload-visible effect the jj CLI produces is REQUIRED parity; only its terminal UX (stdout/`ui.status`/`ui.warning` wording, pager, colours, prompts, `$EDITOR`) is cosmetic. A CLI side effect a story cannot port yet is a ledger defect to close, never an accepted divergence. Applying that rule to the items earlier sections had parked as "cosmetic" or "spec-only" yields the entries below. None of them is new code debt — each was a documented, deliberate skip under the OLD reading._

- **`git remote add` / `set-url` store a relative local path VERBATIM where the CLI stores it resolved to an absolute path (`absolute_git_url`)** [`crates/zanshin-jj/src/git.rs::git_remote_add` / `git_remote_set_url`; CLI `cli/src/commands/git/remote/{add,set_url}.rs` → `absolute_git_url(cwd, url)` @ v0.44.0] — the CLI resolves a relative local path against its process CWD before writing `remote.<name>.url`, so `.git/config` ends up with an absolute path that keeps working from any directory; Zanshin writes what it was given, so a relative path is later resolved by git relative to the repo, which is a different (and fragile) on-disk result. Story 9.5 argued a GUI backend has no CWD worth consulting (FR-JJ-17 pass-through). Severity low. **Follow-up (decision, Ralph):** either resolve a relative local path against the WORKSPACE ROOT (the GUI's natural CWD, matching what the CLI produces when run from the repo) inside the two verbs, or require the UI to pass absolute paths and REFUSE a relative one (`jj.invalid_input`) so the on-disk result can never diverge silently. Pass-through-as-is is the one option the rule excludes.

- **`file_annotate` propagates a store failure for a line's origin commit where the CLI substitutes the root commit** [`crates/zanshin-jj/src/file.rs::file_annotate`, documented as `# KNOWN DIVERGENCE`; CLI `cli/src/commands/file/annotate.rs` @ v0.44.0] — when `get_commit_async` fails for an origin (shallow-then-unshallowed repos), the CLI falls back to the root commit for that line; Zanshin returns `FileError::Backend`, i.e. the whole annotate refuses where the CLI degrades one line. Story 9.4 skipped it because no fixture can construct the state and an unreachable branch would trip the coverage ratchet. Severity low. **Follow-up:** either construct the state in-test (a `git` shallow clone that is then unshallowed, the same `Command::new("git")` fixture style `tests/remotes_write.rs` already uses) so the fallback can be ported AND witnessed, or — if it proves unconstructible — port it anyway with a deliberate, reviewed `exclude_prefix`-free justification per `docs/coverage.md` (the ratchet rule allows a reviewed exception for production code that truly cannot be unit-tested; a documented divergence is no longer an allowed outcome).

- **`evolog` interleaves entries from several start commits with no per-start grouping** [`crates/zanshin-jj/src/commit_views.rs::evolog`; CLI `cli/src/commands/evolog.rs` @ v0.44.0] — `limit` bounds the OUTPUT of `walk_predecessors`, not the start set the revset evaluates to, and rows carry no marker for which start produced them; the CLI's default graph output re-groups per start, so a multi-start `jj evolog -r 'a|b'` reads as two histories where Zanshin's payload is one interleaved list a GUI has to re-derive from `predecessor_commit_ids`. Payload-structure parity rather than an on-disk effect, so the weakest member of this list. Severity low. **Follow-up:** add a per-entry `start_commit_id` (or group index) to `EvologEntry` (`.fbs` in place + codegen + Dart model) and a multi-start witness; decide with the GUI whether ordering should also follow the CLI's per-start blocks.

## Deferred from: spec-epic-9-followup-k-convert-cli-parity (2026-09-06)

_The convert/`jj git init` parity run closed its ledger bullet in full (op split, `trunk()` alias, `.gitignore`). Its review pass surfaced five items it did not close: the first is the one the run expected to leave behind, the rest are pre-existing or newly-created side conditions._

- **The CLI's refusal to colocate inside a linked Git worktree is not ported** [`crates/zanshin-jj/src/convert.rs::convert_colocated`; CLI `cli/src/commands/git/init.rs:209-219` @ v0.44.0] — `jj git init --colocate` over a `.git` that belongs to a linked worktree hard-errors ("Cannot create a colocated jj repo inside a Git worktree.", hinted towards the main repo or `jj workspace add`). `detect_repo` classifies such a directory as `Git` (its `.git` is a gitdir POINTER file), so it reaches `convert_into`, which ACCOMMODATES the shape — reading `is_colocated` rather than refusing — and succeeds where the CLI refuses. Pre-existing since Story 2.12 and outside follow-up K's ledger bullet, but a divergence under Ralph's rule, and untested either way. Severity medium. **Follow-up:** port `is_linked_git_worktree` (three lines of `gix`: `repo.git_dir() != repo.common_dir()`) into `convert_colocated`'s precondition block and surface the refusal through an existing error code, witnessed by a `git worktree add` fixture.

- **A conversion that fails after the alias step orphans the secure-config directory it created** [`crates/zanshin-jj/src/convert.rs`, both verbs' rollback arms] — `config::create_repo_config_file` calls `SecureConfig::load_config`, which creates `<config_dir>/jj/repos/<id>/` with a `metadata.binpb` and writes `.jj/repo/config-id`; the rollback deletes `.jj/` (2.12 D4 / 2.13's `created_dir` branch) and never reaches outside it, so the directory survives with a metadata back-pointer to a path that no longer exists. The CLI cannot reach this state because it never rolls back at all. Documented in three rustdoc blocks rather than fixed, because extending the rollback outside `.jj/` changes the stated reach of the no-data-loss invariant, which follow-up K's intent froze. Severity low. **Follow-up:** decide whether the rollback may delete the directory it just created (it knows the path) or whether the orphan is acceptable; if the former, witness it in `tests/convert_alias_write_failure.rs`, whose current blocker fails BEFORE the directory exists.

- **The `LazyLock` env-var pin the test suites share is sound only by convention** [`crates/zanshin-jj/tests/{convert,git_remotes,git_sync}.rs`, `crates/zanshin-ffi/tests/repo_ffi.rs`] — each sets `JJ_CONFIG` / `GIT_CONFIG_GLOBAL` / `XDG_CONFIG_HOME` from a `LazyLock` forced inside whichever test body wins the race, while sibling test threads are already running: exactly the hazard Rust 2024's `unsafe env::set_var` signature marks. What makes it work is that every test in those binaries calls `pin_env()` as its first statement, which nothing states or enforces. The pattern predates follow-up K (follow-up J introduced it); K only widened the blast radius, because a test that forgets the call now writes a `trunk()` alias into the developer's real `~/.config`. Severity low. **Follow-up:** move the pin to a process-start hook (a `#[ctor]`-style initialiser or a shared `test-helpers` entry point) so it runs before any test thread, and drop the per-test call.

## Deferred from: spec-epic-9-followup-l-op-workspace-name (2026-09-07)

_The `workspace_name` run closed its ledger bullet in full — one helper, all 14 call sites, a creep guard and eleven witnesses. Its review surfaced one item it did not close: a divergence at the SAME observable field, on a path the run's mechanism structurally cannot reach._

- **The `reconcile divergent operations` operation still records `workspace_name: None`** [`crates/zanshin-jj/src` — every `workspace.repo_loader().load_at_head()` call site; jj-lib `RepoLoader::load_at_head` `jj-lib-0.44.0/src/repo.rs:706-729`; CLI `cli/src/cli_util.rs::resolve_operation` `:773-805` @ v0.44.0] — when a read finds divergent op heads, jj-lib merges them and WRITES an operation described `reconcile divergent operations`. `load_at_head` builds it with a literal `let workspace_name = None;` (`repo.rs:712`), so that operation carries no name. The CLI never calls `load_at_head`: it drives `op_heads_store::resolve_op_heads` itself and passes `Some(workspace_name)` into `RepoLoader::merge_operations` (`cli_util.rs:792-799`), so a CLI-written reconcile operation names the workspace. Same field, same op log, same NFR-R-2 parity claim as follow-up L — but not a `start_transaction` call site and not written by a Zanshin verb, so follow-up L's creep guard is structurally blind to it. Reachable in exactly the shape FR-MCP-9 describes: a GUI, an MCP server and an external `jj` CLI writing the same repo. Severity medium. **Follow-up:** replace `workspace.repo_loader().load_at_head()` with a `zanshin-jj` helper that reproduces the CLI's `resolve_op_heads` + `merge_operations(Some(name), Some("reconcile divergent operations"), [])` shape, then `load_at`. That is 64 call sites across 16 modules — every READ verb, not just the writes — so it is the head-load path (ADR-0002 territory), its own run, with its own creep guard; a witness can fabricate the divergent op heads the way `crates/zanshin-jj/tests/op_log.rs:525` already does.

## Deferred from: spec-promote-windowing-splash-to-main (2026-09-12)

_Promoting the windowing-API POC into the real entrypoint closed its intent in full (single entrypoint, no `--windowing` flag, chrome ported onto the Dart-created window, multi-window API promoted). Its review pass applied nine patches and left three items: one consequence of an explicit owner decision, one latent race in an API that has no caller yet, and one verification obligation that an unattended seat cannot discharge._

- **Closing the last window skips the worker's graceful shutdown** [`app/lib/src/features/window/app_windows.dart::_exitProcess`; Flutter SDK `packages/flutter/lib/src/services/binding.dart:502-507`] — the registry exits with `ServicesBinding.exitApplication(AppExitType.required)`, which the framework documents as exiting "immediately without querying the application", so the `System.requestAppExit` round-trip never runs and `AppLifecycleListener.onExitRequested` — the hook `_WorkerLifecycleListener` uses to call `ZanshinWorker.close()` and release the FFI handles — is never reached. ⌘Q still goes through AppKit and shuts the worker down cleanly, so the two quit paths now differ. Before this change AppKit terminated on the last closed window and that path did reach the hook. The mechanism is an explicit owner decision in the story intent ("the registry lifecycle exits via `ServicesBinding.instance.exitApplication(AppExitType.required)`"), which is why it was not "fixed" under review. Practical harm is low — the OS reclaims the handles at process exit and jj holds no lock outside a transaction — but the asymmetry is real and the comment in `worker_lifecycle_module.dart` now documents it rather than hiding it. Severity medium. **Follow-up (decision, Ralph):** either switch the registry exit to `AppExitType.cancelable` so both paths run the same shutdown, or give `AppWindows` an explicit pre-exit hook that closes the worker before the required exit. Doing nothing is defensible too — but then the divergence should be stated in the design doc as intended, not just as observed.

- **`AppWindows.openOrActivate` is not re-entrant** [`app/lib/src/features/window/app_windows.dart:113`] — the `_entries[key]` lookup happens before the `await create(...)`, and nothing records the in-flight creation, so two calls for the same key that overlap both miss the guard and open two native windows, the first of which is then unreachable by key. There is no production caller today (`ZanshinWindowHost` uses `create` + `register` directly), so it cannot bite until the planned project-list window opens project windows per double-click — precisely the gesture that can fire twice. Severity low. **Follow-up:** add a `Map<String, Future<WindowEntry>>` of pending creations, checked and awaited alongside `_entries`, and witness it with two un-awaited `openOrActivate` calls for one key in `app/test/features/window/app_windows_test.dart`; natural to land with the project-list window story that gains the first caller.

- **The ported chrome's visual result is unverified, and so is closing the last window by hand** [`app/macos/Runner/MainWindowChrome.swift`] — story intent decision 5 says "Verify visually that the result matches today's look". `screencapture` has no screen-recording permission on this machine, and the VM-service inspector screenshot documented in the `project-verify-macos-ui-without-screen-permission` memory note renders the Flutter widget tree, not the AppKit layers the chrome is made of, so it cannot answer the question even in principle. What was verified structurally: a CGWindowList probe of the launched debug bundle shows one on-screen window at 1200×800, origin (264,142), alpha 1.0, layer 0 — and a CG height equal to the requested *content* height only holds under `.fullSizeContentView`, so the chrome demonstrably ran; the saved-frame path, the slow-boot splash and two hot restarts were exercised as well. What remains unseen: vibrancy, the 20 pt corner radius, the gray traffic-light rings and their hover cross-fade, and the close-the-last-window gesture (the exit rule is unit-tested against an injected exit, and `q`-quit was exercised). Severity medium. **Follow-up:** one look from Ralph at a debug run — or grant screen-recording permission once so future runs can settle it from the shell.

## Deferred from: spec-splash-card-from-design (2026-09-12)

_The splash rebuild closed its intent in full (560×320 painted card, live status and version channel, reduce-motion rule, visual check against the design SVG). Its review pass applied ten patches and left two items that are product decisions rather than defects._

- **The painted splash is invisible to assistive technology, and ignores the system text size** [`app/lib/src/features/bootstrap/splash_card.dart`, `app/lib/src/features/bootstrap/splash_card_render.dart`] — the kanji lock-up, the ZANSHIN wordmark and the tagline are canvas paint with no `Semantics` node, so a screen reader gets no app identity from the splash at all; the status line is a plain `RichText` with no `liveRegion: true`, so its changes are never announced; and both footer lines use `RichText` with a fixed 11.5/12 px size, which defaults to `TextScaler.noScaling`. The previous Lottie card had no semantics either, so nothing regressed — but this is the first version of the splash that carries text worth announcing. The card is a fixed-geometry design artifact, so honouring the system text size is not a mechanical change: the footer grid (baseline y = 276, right edge x = 524) would have to give. Severity medium. **Follow-up (decision, Ralph):** decide what the splash should announce (an app-identity label plus a live status region is the cheap version) and whether a scaled text size may reflow the footer, or the whole card should scale with it.

- **Nothing regression-tests the painted design; the check is a one-time screenshot** [`app/lib/src/features/bootstrap/splash_card_render.dart`, `_bmad-output/implementation-artifacts/design/splash-flutter-screenshot.png`] — roughly 600 of that file's 678 lines (the four gradients, the top light edge, the wave ornament, the grain layer, the watermark, the lock-up, the wordmark path and its gold shader, the tagline, the divider, the rail and the runner, the inner border) carry no assertion. The design was verified once, by eye, against `design/assets/zanshin-splash.svg`, and that capture is committed — evidence, not a gate. A mistranscribed constant from here on ships green. The repo has no golden-test infrastructure at all, and goldens for a card with three custom fonts and a soft-light blend are exactly the fragile kind, which is why this was not "fixed" under review. Severity medium. **Follow-up (decision, Ralph):** either accept eyeball verification for the splash and say so, or stand up golden tests once — in which case this card is a good first subject, with the grain absent and the ticker frozen so the image is deterministic.

## Deferred from: code review of macos-folder-drop (2026-09-14)

Plan `docs/superpowers/plans/2026-09-13-macos-folder-drop.md`, spec `docs/superpowers/specs/2026-09-13-macos-folder-drop-design.md` (commits 186f065..7d33453).

- **A removed `FolderDropView` keeps its native drag session** [`packages/zanshin_shell_macos/macos/zanshin_shell_macos/Sources/zanshin_shell_macos/FolderDropHost.swift`, `FolderDropView.swift`] — `detach` removes the view but not its `session`; if a view's last target unmounts and remounts during a live drag, a late `draggingExited`/`draggingEnded` on the removed view sends `dragExited(viewId)` and ends the new Dart visit for the same view id. Rare. Fix: clear `session` without sending when the view leaves its window (`viewDidMoveToWindow` with `window == nil`); fold in the next item.
- **`draggingEntered` overwrites an open native session without `dragExited`** [`FolderDropView.swift`] — Dart's `_enter` already closes a stale session and AppKit sent exit/ended in the POC (checklist rows 9, 15); calling `endSession()` first would keep the guarantee inside the view.
- **Non-`PlatformException` errors in the `zanshin_shell/folder_drop` handler are silent** [`packages/zanshin_shell_macos/lib/zanshin_shell_macos.dart`] — `MethodChannel` turns them into a `code: 'error'` reply without reporting, so a decoder `TypeError` or a dispatcher bug looks like "drops silently rejected". Callbacks are already wrapped. Fix: catch, `FlutterError.reportError`, rethrow.
- **A non-String element in `paths` replies `error` instead of `bad-args`** [`zanshin_shell_macos.dart` decoder, `List<String>.unmodifiable`] — native only sends strings; both codes reject natively.
- **A failed `enableFolderDrops` is not retried** [`packages/zanshin_shell/lib/src/folder_drop_dispatcher.dart`] — enabling happens only on a view's 0→1 target count; `attach` only fails on wiring errors, which are reported. Revisit if `unknown-view` ever shows up — that window would stay without drops.
- **Dispatcher tidy-ups** [`folder_drop_dispatcher.dart`] — `_sessions.clear()` in `release` never has anything to clear; `_call` repeats `_report`'s `FlutterErrorDetails` block (only the context string differs). Do it the next time the file is touched.
- **Redundant generation counter** [`FolderDropView.swift` `Session`] — `Session` is a class held by the reply closure, so an identity check would do.
- **Untested dispatcher clauses** [`packages/zanshin_shell/test/folder_drop_target_test.dart`] — an update without a session after exit/drop, a drop whose paths differ from the enter's, returning to a target starting a new visit, the view's last target unmounting mid-drag, and a failing `disableFolderDrops`. Each follows from a tested invariant; add the "new visit" test when the project overview builds hover UI on it.
- **Swift drag session and folder filter have no automated tests** [`packages/zanshin_shell_macos/macos/zanshin_shell_macos/Sources/zanshin_shell_macos/`] — owner's decision (no Swift runner in the gate); verified by a throwaway `swiftc` fixture check (script in the plan, Task 5) and manual Finder drags. After any Swift edit re-run the check and checklist rows 2, 9, 14, 15.
- **Runtime checks not run yet** — hot restart (plan Task 8 row 17) and a drop target inside the top titlebar strip (spec assumption 2; app windows use `fullSizeContentView` with a toolbar and `DragInterceptorView` above the content view there). Run both before wiring drops into the real project overview.
- **Hover during a Finder drag is sporadic with a late exit** — engine behavior found in the POC (spec assumption 4 refuted); hover styling must come from `FolderDropTarget` callbacks. The spec's runtime checklist item "Whether `MouseRegion` reacts during the drag" is now answered and could be reworded.
- **Demo only: project rows call `toggleNode` on tap** [`app/lib/main3.dart`] — no-op for childless nodes; the spec says clicking a group toggles it.

## Surfaced 2026-09-20 while reviewing bookmark sync state (console session, Ralph)

_Ralph pasted a `jj bookmark list --all-remotes` from another project and asked whether Zanshin knows a bookmark's local/remote state, whether local and remote are in sync, the CLI's `(ahead by N commits, behind by M commits)`, and how a Fetch button could be enabled and carry a SourceTree-style count. Three findings, each recorded as a story the same day so they are not lost:_

- **Story 9.24 (remote-change poll, FR-JJ-13c) was in `epics.md` but missing from `sprint-status.yaml`** since 2026-09-12 — added 2026-09-20. It is the pre-fetch "something changed on origin" signal (no commit count, by design); 9.29 gives the post-fetch commit distances, 9.30 the enable rule.

## Surfaced 2026-09-23 while implementing Story 9.27 (effective config stack)

_Implementing `spec-9-27-effective-user-settings-config-stack.md` surfaced items outside its scope or deliberately left as they are:_

- **`pubspec.lock` drifts on every `dart`/`flutter` resolve** (`vector_math` 2.4.2 → 2.4.3) — unrelated to 9.27, reverted from its diff; the lock wants a deliberate `pub upgrade` commit.

## Surfaced 2026-09-23 while implementing Story 9.28 (config surface)

_Implementing `spec-9-28-config-surface-list-get-set-unset-path-edit.md` surfaced items outside its scope or deliberately left as they are:_

- **A broken `conf.d` user file is named by its DIRECTORY, not the file** [`config.rs::add_path_layers` → `file_error(path, …)` with the `load_dir` path; pre-existing] — the start-up refusal of the config verbs (and every other verb) reads `…/conf.d: Configuration cannot be parsed as TOML document: TOML parse error at line 1 …`; the CLI names the file itself (`ConfigLoadError::Parse.source_path`). The GUI still finds the file (the editor halves list every `conf.d` file as a candidate), but the `context` is less precise than the CLI's hint. Fix: prefer `source_path` from the parse error when present.
- **Remote writers keep the CLI's `existing_repo_config_file` rule, not `edit_config_file`** [`config.rs::remove_remote_from_repo_config` / `rename_remote_in_repo_config`] — noted for the record, not a defect: the CLI's `jj git remote remove/rename` resolve their file through `existing_repo_config_file` (no file → no-op, nothing created), whereas `jj config set/unset` use `edit_config_file` (create-forced). Story 9.28 moved all writers onto the shared `load_config_file`/`save_config_file`/`SecureLayer` helpers but kept each writer's CLI selection rule, so observable behaviour is unchanged.

## Surfaced 2026-09-23 while implementing Story 9.22 (file track / untrack)

_Implementing `spec-9-22-file-track-untrack-locked-wc.md` surfaced items outside its scope or deliberately left as they are:_

- **Shared `op_support::build_matcher` still refuses a path entry with a trailing `/` (and `./`, `//`, in-workspace absolute paths) where the CLI normalises it** [`crates/zanshin-jj/src/op_support.rs::build_matcher`, used by `restore`/`absorb` (9.3) and the four file reads (9.4)] — the CLI parses a bare path argument with `RepoPathUiConverter::parse_file_path` (cwd-relative, normalising); Zanshin's shared helper takes jj's internal string form verbatim, so `jj restore dir/` works while `Repo::restore(paths=["dir/"])` is `jj.invalid_input`. Story 9.22's two verbs already parse like the CLI with cwd = the workspace root (`wc_ops::parse_paths`, `RepoPathBuf::parse_fs_path(root, root, entry)`; the matrix row `paths=["nope/"]` requires it); the six older verbs were not touched (out of this story's scope). Pre-existing parity gap. **Follow-up:** move `build_matcher` onto the same parse (it then needs the workspace root) and update its `paths = [""]` / refusal docs + the pinned `build_matcher_treats_an_empty_path_entry_as_the_repo_root` test.
- **No `--at-op` / `--ignore-working-copy` refusal** (`check_working_copy_writable`, `cli_util.rs:1271-1284` @ v0.44.0) — Zanshin has neither global flag, so the CLI's "This command must be able to update the working copy." has nothing to refuse; not ported.

## Surfaced 2026-09-23 while implementing Story 9.26 (implicit snapshot + colocated Git import)

- **The cost of the per-verb precondition on a GUI refresh is unmeasured (unverified, medium if true)** [`crates/zanshin-jj/src/repo.rs::Repo::precondition`; found by the 9.26 review] — every snapshotting verb now reloads the effective config, re-reads the ignore files, resolves the knobs and (without Watchman) scans the whole working copy, exactly like one CLI command does; but one GUI refresh fans out into several verbs, so it scans several times. The intent forbids caching/debouncing (the UI decides when to call), and Story 2.4's "< 100 ms on the large fixture" status criterion was not re-measured. **Follow-up:** benchmark `status()` + `walk_graph` on the large fixture with the precondition (`benches/`), then decide whether the UI must batch its reads or call `snapshot()` once per refresh.
  - *2026-09-30, Story 4.10 — the graph half is measured* (`crates/zanshin-ffi/benches/graph_topology.rs`, medians): `Repo::snapshot()` on an unchanged tree costs ~1.7 ms on `medium` and ~2.5 ms on `large-10k` (loose and packed) — the fixtures' working copies are tiny, so this is the fixed per-verb share (config load, ignore files, a small scan) — out of 5 ms (`medium`) / 22–26 ms (`large-10k`) for the whole `graph_topology(all())` call. The graph view's refresh now runs ONE precondition (the topology call); its content pages run none. A real working copy scans longer (28 ms on the 1.4k-commit repo measured 2026-09-26); the `status()` half stays unmeasured.

## Surfaced 2026-09-24 — Story 9.26 follow-up review

_Follow-up review of `spec-9-26-implicit-snapshot-colocated-git-import.md` (commits fadbbfc + c073636, verified against HEAD after 9.28 and the 9.27/9.22 follow-ups). Patched in the same pass: the Git import options are read inside the precondition's `import git refs` step where the CLI reads them (a malformed value now leaves `import git head` / `snapshot working copy` in the op log, as the CLI does), `git_import_options` type-checks all four `GitSettings` keys, plus wire/ok-arm/`git_refs_rebased` witnesses and doc fixes. The precondition's own op-log parity was re-checked against v0.44.0 and found equal. One item needs a decision; the rest are PRE-EXISTING op-log divergences in the finishing verbs, found by the pass's CLI-parity layer (three of them were already tracked and are cross-referenced, not duplicated in substance):_

- **Re-found, already tracked:** the linked-worktree convert refusal ("The CLI's refusal to colocate inside a linked Git worktree is not ported") and the unnamed `reconcile divergent operations` op ("…still records `workspace_name: None`") — both pre-existing, unchanged by 9.26.

## Surfaced 2026-09-24 while triaging the 9.22–9.28 follow-up decisions (console session, Ralph)

_Ralph's decisions on the open items of the 9.22/9.26/9.27/9.28 runs and follow-up reviews. Each item became a story (epics.md 9.32–9.40, rows in `sprint-status.yaml`); the originating bullets above carry a **MOVED 2026-09-24** marker._

- **Warnings become a coded channel, not one-off fields** → **Story 9.32** (`9-32-warning-channel-every-envelope`). Ralph asked for an HTTP-like status with a code the UI can act on (missing identity → offer to configure it) instead of parsing a description. Decided: `Envelope.warnings: [Warning { code, message }]` on ok and error envelopes — a LIST, because several warnings hold at once — with codes in the error registry, one code per CLI `ui.warning_*` site on ported paths; `ui.status` lines stay typed facts, hints are not ported. `MutationResult.identity_missing`, `Precondition.working_copy_immutable_new_commit` and `.jjconflict_files_present` fold into it. Prerequisite of 9.33 and 9.35.
- **Creation paths report identity and the conversion snapshot** → **Story 9.33** — Ralph: "extend the return value" for both the 9.27 follow-up's `identity_missing` item and the 9.26 follow-up's convert-snapshot-report item.
- **Snapshot knobs in the CLI's order** → **Story 9.34**; **Dart error results keep precondition + warnings** → **Story 9.35**; **Finder/Dock launch environment** → **Story 9.36** (Ralph decided option (a) the same day: resolve the login-shell environment at start-up); **secure-config fix-ups at every command start** → **Story 9.37**.
- **Verified while writing 9.37:** the CLI's `default_config_migrations()` (key renames via `jj_lib::config::migrate`, applied at every start-up) is EMPTY at v0.44.0 and Zanshin applies none — no gap today; re-check at every `jj-lib` pin bump.

## Surfaced 2026-09-24 while implementing Story 9.32 (warning channel)

_The deferrals of `spec-9-32-warning-channel-every-envelope.md` (§ Deferrals, plus two from its review pass); every other CLI @ v0.44.0 `ui.warning_*` site on a ported path is a registered warning code (`docs/rust-error-codes.md` § Warning Codes, with the out-of-scope list and its owners)._

- **`trunk()` resolution fallback is not ported** [CLI `cli/src/cli_util.rs:545-552` @ v0.44.0] — the CLI falls back to `root()` (with a warning) when the configured `trunk()` alias fails to resolve; Zanshin has no such fallback, so neither the behaviour nor its warnings exist. Behaviour gap, not a warning gap: port the fallback and its warnings come with it. Severity low.
- **"Workspace no longer exists" is an error in Zanshin, a warning in the CLI** [CLI `cli/src/cli_util.rs:2437-2442` @ v0.44.0; Zanshin `mutate.rs::finish_transaction`] — when an operation (e.g. an `undo`) leaves the current workspace without a working-copy commit, the CLI warns "The current workspace '…' no longer exists after this operation. The working copy was left untouched."; Zanshin errors after committing instead. Recorded divergence, not a warning code. Severity low.
- **`status`'s conflict lines have no typed data** [CLI `cli/src/commands/status.rs` @ v0.44.0] — the CLI prints unresolved-conflict and conflicted-bookmark lines through its status formatter (not `ui.warning_*`, so no warning code); `Status`/`Bookmarks` carry no conflict facts for them. Severity low; a payload widening when the UI needs it.
- **Three CLI start-up environment steps are not ported for every verb** (review pass) [CLI `cli/src/cli_util.rs:934-966`, `:1092-1114` @ v0.44.0; Zanshin `snapshot.rs::CommandEnv::load` (was `Knobs::read` until Story 9.34), `repo.rs::Repo::resolve_workspace_root`] — `WorkspaceCommandEnvironment::new` loads the fileset, revset AND template alias tables and parses `revsets.short-prefixes` (fallback `revsets.log`) for EVERY workspace command, `jj workspace root` included (`workspace_helper_no_snapshot`). Zanshin's pre-verb snapshot ports the fileset/revset alias loads and the `immutable_heads()` parse only: the `[template-aliases]` load (its declaration parser is jj-cli's `TemplateAliasParser`), the short-prefixes parse on non-graph verbs and `zanshin_workspace_root`'s environment (it loads no config) are missing — and with them their warnings AND their start-up refusals (an unparseable `revsets.short-prefixes` fails every CLI command). Recorded in the registry's out-of-scope list. Severity low.
  - **2026-10-20, closing run of Story 9.51 (commit d8e4c60):** the `[template-aliases]` load and the `revsets.short-prefixes` parse now run in `snapshot::CommandEnv::load` for every start-up-environment verb, with their warnings and refusals; left: `zanshin_workspace_root`'s environment.

## Surfaced 2026-09-24 while implementing Story 9.33 (creation paths report)

_The deferrals of `spec-9-33-creation-paths-report-identity-snapshot.md` (§ Deferrals). Every other CLI @ v0.44.0 `ui.warning_*` site on the creation flows is a registered warning code or an out-of-scope entry in `docs/rust-error-codes.md` § Warning Codes._

- **The CLI's start-up environment on `clone` / `init`** [`crates/zanshin-jj/src/repo.rs::Repo::init` / `Repo::clone`; CLI `cli/src/cli_util.rs:936-966` @ v0.44.0, `for_workable_repo`, run twice by `jj git clone`] — the alias-table loads, the `immutable_heads()` / short-prefixes / template parses, their warnings and their start-up refusals, and `clone`'s became-immutable check in its checkout finish (which needs that parsed set) are not ported to the non-converting creations. The conversions DO build the start-up environment (their alias and `immutable_heads()` warnings are ported; Story 9.34). Comes with the start-up-environment port Story 9.32 deferred; for `clone` it is Story 9.20's parity. Severity low.
  - **2026-10-20, Story 9.20:** `init` and `clone` build the alias tables and `immutable_heads()` (clone twice, as the CLI) with their warnings, and the clone's finishes rebase against the resolved immutable set. (commit 9066268); left: the template / short-prefixes parses, Story 9.32's start-up-environment deferral like every other verb's.
  - **2026-10-20, closing run of Story 9.51 (commit d8e4c60):** `init` / `clone` now load the template aliases and parse `revsets.short-prefixes` too (`creation.rs::workable_env` builds the full start-up environment).
- **No Dart real-cdylib witness for a SUCCESSFUL clone** [`packages/zanshin_core/test/worker/creation_test.dart`] — the clone's fetch runs a `git` subprocess whose `Child::wait()` fails inside any `dart test` process (the Dart VM reaps its children — the same limitation `mutate_test.dart` records for `gitFetch`). The clone's `jj.checkout_files_skipped` witness was `crates/zanshin-ffi/tests/repo_ffi.rs::clone_into_a_colliding_target_warns_that_a_checkout_was_skipped` (plain `cargo test`; since Story 9.20 that colliding clone is refused like the CLI's, so the witness became `clone_into_a_colliding_target_is_refused_and_keeps_the_file`); the Dart test covers `cloneRepo`'s refusal arm. Also means a clone from a Flutter app process may hit the same wait failure — unverified. **Check (Story 6.4a, when it wires the app's fetch):** run a `cloneRepo` and a `gitFetch` from the running macOS app through the worker against a `file://` source; if either fails with "Failed to wait for the git process", the app needs the same fix the test harness lacks. Severity low.
  - **2026-10-20, check:** the clone half passed — the running debug app (`flutter run -d macos`) cloned a local `file://` bare repository through the Projects window's clone form and the real worker (Story 9.52's helper isolate): the folder was created, `README.md` checked out, the worker logged `repo cloned session=1 → handleId=0` and the project window opened on the new handle; no "Failed to wait for the git process" in the log. Left: the same check for `gitFetch` from the running app, and the Dart test witness itself.
- **No end-to-end witness of `jj.clone_cleanup_failed` through `Repo::clone`** (review pass) [`crates/zanshin-jj/src/repo.rs::roll_back_clone`] — pinned at the helper and on a synthetic FFI envelope only. The one fault-free trigger was the data-loss path above, which `spec-clone-rollback-keeps-existing-jj.md` closed (2026-09-24); an end-to-end witness now needs a fault seam (a `.jj/` the clone created that cannot be removed). Severity low.

## Surfaced 2026-09-24 while fixing the clone-rollback data loss (spec-clone-rollback-keeps-existing-jj.md)

- source_spec: `_bmad-output/implementation-artifacts/spec-clone-rollback-keeps-existing-jj.md`
  status: RESOLVED 2026-10-20 (spec-9-20-git-push-clone-init, commit 9066268) — any non-empty destination, an existing workspace included, is refused first with the typed `jj.destination_not_empty`, like the CLI.
  summary: A clone into an existing jj workspace is refused only as a generic `CloneFailed` carrying jj-lib's "The destination repo (…) already exists" text — no typed code, unlike convert's `RepoError::AlreadyJjRepo`.
  evidence: A UI that wants to offer "open it instead" would have to string-match the reason. The CLI refuses any non-empty destination first ("Destination path exists and is not an empty directory", `cli/src/commands/git/clone.rs:187-192` @ v0.44.0) — Story 9.20's destination parity decides the typed refusal (and its code) together with that check. Severity low.
- source_spec: `_bmad-output/implementation-artifacts/spec-clone-rollback-keeps-existing-jj.md`
  summary: The conversions' rollback removes a DANGLING `.jj` symlink it did not create.
  evidence: `convert_colocated` / `convert_import` gate on `detect_repo`, whose `.jj` check follows symlinks, so a dangling `.jj` link passes as "no jj repo"; `init_external_git` then refuses it (`DestinationExists`) and the rollback `remove_dir_all(<root>/.jj)` deletes the link (`crates/zanshin-jj/src/convert.rs::convert_colocated_steps`, `convert_import_steps`). Pre-existing; only a broken symlink is lost (no workspace — a real `.jj/` is refused by `detect_repo` first). Fix: the clone's `NotFound`-only pre-existence guard. Severity low.

## Surfaced 2026-09-24 while reviewing Story 9.34 (snapshot knobs after the Git head import)

_The deferrals of `spec-9-34-snapshot-knobs-after-git-head-import.md` (frontmatter `deferred:`), mirrored here. All pre-existing since Story 9.26 / 9.22 unless noted._

- **A snapshot-knob fault's `jj.config_error` reason carries a `config error: ` prefix, a start-up-environment fault's does not** [`crates/zanshin-jj/src/wc_ops.rs::auto_tracking_matcher` / `snapshot_options`, `mutate.rs::cfg`] — the two wc_ops helpers map `ConfigError` with `cfg`, which keeps its Display ("config error: …"), and `PreconditionError::Config`'s Display adds it again ("config error: config error: …"). Pre-existing for `snapshot.auto-track` and file track/untrack's own reads; Story 9.34 moved the precondition's `snapshot.max-new-file-size` read onto the helper (bare before) and the non-table `[fileset-aliases]` fault the other way (bare now, via `CommandEnv::load`). No test pins the exact context text. **Fix:** one form (bare, as `From<ConfigError>` gives) in both helpers + `assert_eq` on the reason. Severity low.
- **The error registry's `jj.config_error` row does not list the pre-verb snapshot** [`docs/rust-error-codes.md:56`] — neither the start-up refusal (before the Git import/export lock, nothing written) nor the snapshot-knob refusal (after a colocated `import git head`, which stays; partial precondition). The FFI wrappers' rustdoc carries both. Severity low.
- **`zanshin_file_track` / `_untrack`'s `jj.config_error` bullets name only their own keys** [`crates/zanshin-ffi/src/file_ops.rs`] — the pre-verb snapshot also refuses an unparseable `snapshot.auto-track` and a bad `immutable_heads()` alias / non-table alias layer on both. Severity low.
- **`jj.stale_working_copy` "nothing is written" is untrue after a colocated head import** [every FFI wrapper's stale bullet, `docs/rust-error-codes.md:79`] — `snapshot_impl` commits `import git head` before `snapshot_working_copy`'s stale check refuses (as the CLI, `cli_util.rs:1298-1326`, `:2079` @ v0.44.0). Severity low.

## Surfaced 2026-09-25 while implementing Story 9.35 (Dart error results keep precondition + warnings)

_Implementing `spec-9-35-dart-error-results-keep-precondition-warnings.md` (bridge-only: no Rust, schema or codegen change) surfaced one Rust-side gap outside its scope:_

- **A verb that panics after its precondition loses the report** [`crates/zanshin-ffi/src/envelope.rs::catch`, panic arm] — `catch` maps `Err(panic)` to `err_never_unwind(INTERNAL_PANIC, …, None)`: the `internal.panic` envelope carries no `precondition` and no `warnings`, even when the pre-verb snapshot already ran (and maybe wrote operations) before the panic. Dart now surfaces every error envelope's report on `ZanshinFfiException`, so this is the one RUST error arm that still arrives empty. The worker's own synthesized envelopes carry none either (`packages/zanshin_core/lib/src/worker/zanshin_worker.dart`): `ffi.invalid_handle` from `_invalidHandleEnvelope` (no verb ran, so there is nothing to lose) and `internal.dispatch_error` from the dispatch `catch` (a Dart-side dispatch failure, which may follow Rust work whose report is then lost). Only reachable through a panic (the `catch` is a backstop the code aims never to hit). **Fix (Rust):** keep the partial `CallReport` reachable from the panic arm (e.g. record it outside the unwind boundary before the verb body runs). Severity low.

## Surfaced 2026-09-25 while implementing Story 9.36 (Finder launch sees the login-shell environment)

_Implementing `spec-9-36-finder-launch-login-shell-environment.md` left these gaps by design (the spec's Never list) or outside its scope:_

- **jj-lib's other subprocesses and gix's in-process reads still see the launchd environment** [`jj-lib-0.44.0/src/gpg_signing.rs:187,269`, `ssh_signing.rs:157`, `git_backend.rs:925` (`run_git_gc`); gix's config reads — e.g. `wc_ops.rs::base_ignores`' `config_snapshot()` / `gix::config::File::from_globals()` — read `HOME`, `XDG_CONFIG_HOME`, `GIT_CONFIG_*` from the process] — jj-lib offers no environment hook for signing or `git gc`, and gix reads the process environment directly. A Finder-launched Zanshin can therefore sign with a different `gpg`/`ssh-keygen` (or none on `PATH`) and resolve a different global git config than the terminal `jj`. Fix needs an upstream hook (or `std::env::set_var` at start-up, which the spec rules out). Severity medium for signing users.
- **The UI does not surface `env.login_shell_unresolved` yet** [`app/lib/main.dart::_adoptShellEnvironment` (was `_startApp` before the 2026-09-25 redirect)] — the warning is only logged (`zanshin.bootstrap`, `<code>: <message>`). A user whose rc file hangs or fails silently gets the launchd environment with no visible hint. UI is Ralph's scope.
- **Variables the rc file UNSETS stay in the `git` subprocess environment** [`crates/zanshin-jj/src/environment.rs::git_subprocess_options`] — jj-lib applies `GitSubprocessOptions::environment` with `Command::envs` on top of the inherited process environment (no `env_clear`), so the map can add and override but never remove. The config stack is unaffected (it reads the adopted map alone). Severity low.
- **`zanshin-mcp` never adopts** [`crates/zanshin-mcp`] — the MCP server is launched by its client with the client's environment and keeps reading the process environment; no adoption call exists there (spec: no `zanshin-mcp` change). Revisit if an MCP client launched from the Dock shows the same drift.

## Surfaced 2026-09-25 while implementing Story 9.37 (secure-config fix-ups at every command start)

_Implementing `spec-9-37-secure-config-fixups-every-command.md` left these residual divergences from the CLI (the spec's Never list or outside its scope):_

- **The `&self` accessors run no fix-up** [`crates/zanshin-jj/src/repo.rs::log_defaults` / `workspace_root` / `resolve_workspace_root`] — the spec keeps them side-effect-free, so they read the state as of the handle's last open or precondition-running verb. The CLI's `jj workspace root` is a command and runs the start-up fix-up (a copied repo forked, a deleted secure dir regenerated, a legacy file migrated) before it answers. Severity low.
- **A malformed id file keeps Zanshin's path-named refusal** [`config.rs::SecureLayer::fix_up` → `resolved_path()` pre-check] — `<dir>/config-id: invalid config ID (expected 20 ASCII hex characters)` (`jj.config_error`), where the CLI fails with its internal "Failed to determine the secure config for a repo: Found an invalid config ID" (`command_error.rs:754-758`). Same refusal, nothing written either way; only the text differs. Severity low.
- **The `edit` halves fix up under a broken stack** [`config_cmd.rs::file_read_with` / `file_write_with` → `config::fix_up_layers`] — they run the fix-up of both layers even when a user/system/repo file does not parse, whereas every CLI command (its `jj config edit` included) refuses at start-up before the fix-ups (a broken system/user file) or between them (a broken repo file stops the workspace fix-up). Deliberate: the halves are the GUI's repair path and load no stack. Severity low.
- **`JJ_RANDOMNESS_SEED` seeds separate RNGs** [`config.rs::secure_rng`, used by `SecureLayer::fix_up` (one per pass) and `SecureLayer::create_path` (one per call)] — the CLI shares ONE seeded `ConfigEnv.rng` per command, so a fix-up followed by a `config path --workspace` draws different ids than the CLI would. Worse, a seeded COPY whose fork draws its original's id writes into the original's secure dir, and the kind is then classified `ConfigRegenerated` (same id before and after) instead of `ConfigCopied`. Only with the seed set (tests, reproducibility runs). Severity low.
- **The creation paths' final re-open runs the fix-up** [`repo.rs::init_workspace` / `clone_reported`, `convert.rs` → `Repo::open`] — a no-op on the freshly created workspace (no id file, no legacy file); its warnings, if any, are dropped via `warning::log_dropped("Repo::open", …)`. Severity none today.
- **Every test-binary run leaves its XDG temp dir behind** [`crates/test-helpers/src/lib.rs::leaked_xdg_config_home`, `TempDir::keep`] — one kept dir under `$TMPDIR` per test binary per run (the pinned `$XDG_CONFIG_HOME` must outlive every test thread), plus whatever the fix-ups migrated into it. The OS temp cleaner reclaims them eventually. Severity low.
- **The UI does not show the fix-up notices yet** [`packages/zanshin_core/lib/src/worker/repo_handle.dart::OpenedRepoHandle.warnings`] — `openRepo`'s warnings (and the config results' / verb results' `jj.config_*` notices) have no consumer in `app/`; a user whose legacy config was migrated is not told. UI is Ralph's scope.

## Surfaced 2026-09-26 while researching the commit-graph view and authoring Stories 4.10–4.12 / Epic 10 (console session, Ralph)

_Ralph showed a mockup of the main view (commit cards at (row, lane), elbow lines, two-axis scrolling; `_bmad-output/initiative-zanshin/research/commit-graph-mockup-2026-09-26.webp`) and asked how to build it without a `ListView`, how to virtualize it and how to size the scrollbars before everything is loaded. Research with verified evidence and a tested POC: `_bmad-output/initiative-zanshin/research/technical-commit-graph-virtualization-research-2026-09-26.md` (POC: `app/lib/main4.dart` + `app/lib/src/features/graph_poc/`). That became Stories 4.10–4.12 (graph backend/bridge; Epic 4 reopened) and Epic 10 (the view itself, built by Claude at Ralph's explicit request). The items below fall outside those stories:_

- **The CLI draws at most one missing-edge stub per node; Zanshin emits every `Missing` edge.** Low.
  - Evidence: `cli/src/commands/log.rs:250-272` @ v0.44.0 keeps only the LAST `Missing` target and appends it after the direct/indirect edges. `crates/zanshin-graph/src/stream.rs:56-60` and `crates/zanshin-graph/src/lane.rs:266-279` keep each `Missing` edge in stream order.
  - Lanes are unaffected: a `Missing` edge never reserves a lane and never continues the own lane.
  - But a renderer that draws one stub per `Missing` edge shows more stubs than `jj log` for a node with several out-of-set parents.
  - Found while verifying the graph research at the pinned tag. Not in the 4.8 parity catalog (`_bmad-output/specs/spec-4-8-log-rows-cli-parity/cli-log-parity.md:71`).
  - **Follow-up:** collapse the edges in `stream.rs` (parity at the source) or draw one stub per row in the view (Epic 10). Decide together with Story 4.12's choice on whether a `Missing` edge's target id stays on the wire.
- **No lane cap — `all()` over many long-lived heads can be hundreds of lanes wide.** Low until measured.
  - Evidence: `crates/zanshin-graph/src/lane.rs:211-220` (slots are cleared, never removed), `:249-251` (each child's continuation keeps its own lane for a parent that has not arrived yet), `:389-396`.
  - Width is the peak number of concurrently open segments: every branch emitted above its fork point holds a lane down to the fork row.
  - The committed fixtures peak at lane 3 (`crates/zanshin-graph/tests/stream.rs:388-392`), so this is unmeasured on a real repo. Story 4.11's `lane_count` makes it visible.
  - Whether the view needs horizontal compaction or a cap is a product decision for Epic 10.
- **The graph perf numbers come from a loose-object fixture.** Low.
  - Evidence: `large-10k` has 30,003 loose git objects and no pack (research 2026-09-26). A cold per-commit load costs 25-37 µs in batches of up to 200 ids, but 115-190 µs in longer runs; the cause was not investigated.
  - Story 4.10's bench runs on the same fixture, so its content-page numbers may not transfer to a packed repo.
  - **Follow-up:** one run on a `git gc`-packed copy before tuning the page size.
- **The default `revsets.log` selects every commit on the committed and generated fixtures.** Low.
  - Evidence: `crates/zanshin-jj/src/revset.rs:33` `DEFAULT_LOG_REVSET`. `cargo xtask gen-fixture` sets local bookmarks only — no tags, no remote bookmarks (`crates/xtask/src/tasks/gen_fixture.rs:263-268`, `:327-332`) — and tiny ships no tags (`crates/zanshin-jj/tests/view.rs:88`). So `trunk()` is `root()` and `builtin_log()` is effectively `all()`.
  - The research's "the default log grows with mutable work, not with history" is inferred from the definition (`cli/src/config/revsets.toml` @ v0.44.0), not measured.
  - Every default-revset number taken on these fixtures is an `all()` number.
- **`--limit` / `--reversed` stay unported, and their revisit trigger disappears if windowing is replaced.** Low; decide when the view offers "oldest first".
  - Evidence: `_bmad-output/initiative-zanshin/archive-v6/epics.md` Story 4.4 "Delivered" note; `_bmad-output/implementation-artifacts/epic-4-context.md:28` says to revisit "when windowing returns".
  - Story 4.10 proposes replacing row-range windowing with complete geometry. If Ralph accepts, windowing never returns.
  - `--reversed` is not presentational: the CLI collects the (limited) topo stream and renders `reverse_graph` of it (`cli/src/commands/log.rs:235-239` @ v0.44.0). Those lanes differ from a flipped forward layout, so an "oldest first" view needs its own geometry pass.
- **Fallback if whole-revset geometry ever gets too big: let the scroll extent grow while rows stream in.** Low; not needed at the 10k baseline.
  - Evidence: rows are final when emitted (`crates/zanshin-graph/src/lane.rs:149-154`; research §3).
  - A view could therefore append rows and grow its content height monotonically as the stream delivers them, with the scrollbar thumb shrinking.
  - Caveat: until the stream ends, dragging to the end means nothing, and "scroll to @" works only once `@`'s row has arrived.
  - Record it as the escape hatch, not a plan.
- **`abandon` does not report the bookmarks it deleted** [`packages/zanshin_core/lib/src/ffi/mutation_result.dart:167-211`; CLI `cli/src/commands/abandon.rs:138-163` @ v0.44.0]
  - `MutationResult` carries `newOpId`, `newChangeIds`, `abandonedChangeIds`, `workingCopyChangeId`, `finish` and `warnings`, and nothing else.
  - The CLI diffs the local bookmarks before and after and prints "Deleted bookmarks: …". When a deleted bookmark had tracked remotes, it also prints a push hint.
  - 10.9 cannot show this fact and must not work it out in Dart. Backend follow-up: a field on the abandon result. Severity low.
- **The shipped verbs lack CLI parameters that the UI would have to offer** [`packages/zanshin_core/lib/src/worker/repo_handle.dart:228` `describe`, `:242` `newChange`, `:271` `abandon`, `:145` `graphSlice`; CLI @ v0.44.0 `abandon.rs:61`, `:65`; `new.rs:72`, `:76`, `:118`, `:158`; `describe.rs:53-57`; `log.rs:93`, `:143`, `:236`]
  - `abandon` has no `--retain-bookmarks` and no `--restore-descendants`.
  - `new` has no `-m`, `--no-edit`, `-A` or `-B`.
  - `describe` takes one change id where the CLI takes revsets.
  - `graphSlice` has no `--limit`, no `--reversed` and no path arguments.

  Under the pass-through rule each of these is a backend gap. Epic 10 offers only what the verbs expose (10.9). Severity medium (parity).
- **The UI has no open-project flow** [`app/lib/src/features/projects/home_dialog.dart` lists the mock `kProjects` (`app/lib/src/shared/data/mock_data.dart:377`)] — the graph needs an open `RepoHandle`, and the FR-JJ-17 detect → open/convert UI has no story. Until one exists, 10.5 opens an explicitly given path. Severity medium: it blocks real use, not development.
- **No identity-remedy UI** — a `jj.identity_missing` warning ("set your identity", 9.32's motivating example) has no story. 10.9 only surfaces warnings. Severity low.
- **No golden-test setup** — the repo has no golden tests, and Inter / JetBrainsMono would need to load in tests. Epic 10's visual review is therefore manual, in the demo host. Add a golden setup only if Ralph wants one. Severity none.

_Added the same day after Ralph's answers and his near-final HTML design (`_bmad-output/implementation-artifacts/design/JJ Desktop Client.html`), while re-planning Epic 10 on it:_

- **The research doc still recommends the mockup reading that the design overrode** [`_bmad-output/initiative-zanshin/research/technical-commit-graph-virtualization-research-2026-09-26.md:7`, `:29`]. Low.
  - Line 7 cites the mockup as the design input.
  - The §1 "Nachtrag" recommends keeping `jj log` order, with the time column as labels only.
  - The HTML design export (`_bmad-output/implementation-artifacts/design/JJ Desktop Client.html`) supersedes both: its Time layout reorders and packs rows into buckets.
  - **Follow-up:** add a dated note to the research doc. §1–§5 stay valid for the viewport mechanics, except §5's colour pitfall (colour by opening edge), which is moot under the design's one gray plus gold.
- **The design sources and the research that Epic 10 cites are not committed** (git status at the re-plan). Low.
  - Untracked (`??`):
    - `_bmad-output/implementation-artifacts/design/graph-view.jsx`, `graph-data.js` and `graph.css`;
    - the research doc `technical-commit-graph-virtualization-research-2026-09-26.md`;
    - `commit-graph-mockup-2026-09-26.webp`.
  - Modified and uncommitted (`M`): `design/app.jsx` and `design/JJ Desktop Client.html`. So every APP:line citation also fails to reproduce at HEAD.
  - Every re-planned Epic 10 story cites these files by file:line.
  - **Follow-up:** commit them with the re-plan, by explicit path, or drop the mockup. That is Ralph's call.
- **The PRD's graph FRs still describe the `jj log` lane model, and FR-GR-4 / NFR-P-2 point at a renumbered item** [`_bmad-output/initiative-zanshin/prd-zanshin/prd-zanshin.md:234-237`, `:312`]. Low.
  - FR-GR-1 (pvigier "straight branches" lane assignment) and FR-GR-2 (rows with `lane`, `edges_below`, `color_idx`) describe the lane graph that the re-planned view no longer draws. Epic 10 consumes Story 4.11's layered layout instead.
  - FR-GR-4's 2026-09-26 amendment (NFR-P-2 refers to it) cites "epics.md Story 10.2 item 7", which the re-plan renumbered.
  - It also says only a free layout needs every timestamp. In fact every time-based mode does, including the design's fixed Time rows.
  - **Follow-up:** amend FR-GR-1 / FR-GR-2 in 4.11's re-plan. Re-point FR-GR-4 / NFR-P-2 to the Epic 10 header's "Backend dependencies", and say that every time-based mode needs all timestamps.
- **Four `deferred-work.md` notes point to Epic 10 stories whose scope moved** [`_bmad-output/initiative-zanshin/deferred-work.md:452`, `:483`, `:555`, `:568`]. Low.
  - `:452` says "10.1 / 10.5 / 10.8 / 10.9 each export". 10.1 exports nothing any more; the exporters are 10.5, 10.8, 10.9, 10.12 and 10.14.
  - `:483` still holds (10.5 exports `ZanshinFfiException` / `Precondition`).
  - `:555` says "10.5 opens an explicitly given path". The real-repo dev host moved to 10.12.
  - `:568` says 9.28 shipped `configSet(ConfigScope.repo, …)`, "which 10.7's Save uses". The design's toolbar has no Save (see the Save bullet below).
  - **Follow-up:** re-point these notes.
- **No line statistics for files or commits** [`packages/zanshin_core/lib/src/ffi/working_copy_status.dart:50` `FileChange` = path, kind, fromPath; design APP:804-807, :835-838, :1356-1358]. Low.
  - The design shows +/− per file and per commit, in the detail panel and in the describe editor.
  - No API returns line counts, and Epic 5 has no stats story.
  - 10.8 hides them until a backend exists, e.g. a `jj diff --stat`-like count.
- **Every time-based mode needs every commit's timestamp before layout** [jj-lib 0.44.0 `default_index/readonly.rs:693-696`: generation numbers, no timestamps; design GV:161-172; spike SPEC §2, §4.2]. Medium; it decides the cost of Time and free at 10k–100k.
  - Time rows depend on each commit's bucket, and the spike's `free` y depends on each commit's time. The index carries no timestamps.
  - Story 4.10 as written moves timestamps into lazily loaded content.
  - One of three options must be chosen in 4.10/4.11:
    - the geometry pass loads every commit, about 1.2 s at 10k, giving back most of 4.10's gain;
    - a persistent commit-id → timestamp cache (commit-intrinsic, so it never goes stale);
    - the time-based modes are restricted to small revsets.
  - Story 10.13's outcome does not remove this; only a Compact-only product would.
- **What Epic 10 needs from the re-plans of 4.11 and 4.10** [GV:140-225; `spikes/graph-layout-ab/SPEC.md`]. Medium.
  - **4.11, modes.** All three modes behind a mode enum (compact, time, free), with rows in 1/U units plus `unit` and `rows` (SPEC §3). 10.13 decides which ones the product exposes, but 4.11's build does not wait for it.
  - **4.11, still open** (the spike does not fix these; each needs Ralph or the re-plan):
    - blocked-merge routing, which runs behind cards and collinear with the chain and pushes the continuation off its lane (prototype defect 2; SPEC D9, §11.4). The spike's synthetic inputs have many, e.g. 229 blocked merges on `synth-10k` (compact, greedy), so Epic 10's route invariant stays a counted report until this is fixed;
    - free-mode buses passing behind cards (SPEC D8, §11.1), if free mode ships;
    - a real source for the hand-set `priority` (SPEC §11.2; a stand-in today);
    - lane-order stability across reloads (SPEC §11.5): "Min. crossings" is global, so one operation can reshuffle columns.
  - **4.10, elided counts.** The layout neither outputs Missing edges nor counts elided commits (SPEC §0, §3, D2). So the stub comes from 4.10's Missing edges, and N, if 10.4 design question (a) keeps it, needs a 4.10 geometry field or a separate count call. The prototype's per-parent DFS is O(h) per Missing parent, and jj's bounded Missing walk differs from it.
  - **Already fixed by the spike**, credited here so the re-plan does not redo them: the Time topological clamp (D1); a loop instead of the `rowOf` recursion (§4.2); no duplicate parent edges (§2, V3); O(n log n) lane packing and O(E log n) blocked checks (§4.3–§4.4); budgeted sifting instead of the factorial / O(E²) optimiser, which also counts crossings of edges that share a node (§4.6, D5).
  - Also: the mock's `wq` default-revset flag is wrong. jj shows 13 of the 22 commits, with the stub under `vr` (GD:1-2, :17), so `graph-data.js` is not a test oracle for the default revset. The spike's design oracle keeps the mock's flags on purpose; 10.1 records a CLI-faithful variant next to it.
- **Design chrome and panels outside Epic 10** [APP:135-171, :206-308, :313-350, :956-972, :1054-1080, :1983-2178, :2263-2271]. Low. They are Ralph's UI, and no Epic 10 story covers them:
  - the window header: Fetch / Pull / Push / New, the system/dark/light theme switch, and a "?" help button with no action;
  - the status bar: "@ branch", taken from `data.js` BOOKMARKS and stale relative to the graph's @ (APP:957), and a "⌘K palette" hint although no palette exists;
  - the nav rail, and the placeholder Workstreams / Reviews / Undo Timeline panels; *(Resolved 2026-10-16 for Workstreams: dropped everywhere, decision 16.26; 11.10 removes the remnants.)*
    - **2026-10-30, Story 11.10:** the Workstream remnants are gone with the mock files; `app/lib` and `app/assets` hold no `workstream` (commit 9a7f3c6); left: the bullet's other chrome items, for their own stories.
  - the Projects (Home) dialog, and the Density tweak;
  - dead flyout code that is never opened;
  - App's own Esc handler (APP:2263-2271), which clears the selection of the old column view. That view is no longer mounted (APP:2484).

  The graph's global Esc (GV:541-548) is prototype defect 11, owned by 10.6. This extends the 2026-09-26 bullet "the mockup's window chrome has no story".

## Surfaced 2026-09-26 while re-planning Stories 4.10–4.12 after the layout A/B (console session, Ralph)

_Ralph decided to run the commit-graph layout in Dart on the worker isolate (`spikes/graph-layout-ab`, README "Review 2026-09-26"), and Stories 4.10–4.12 were re-planned on that. Measurements were taken the same day on a copy of a real 1.4k-commit repo kept outside the repo; only counts and timings are recorded. The items below fall outside the re-planned stories, or update earlier bullets of the 2026-09-26 section:_

- **Status of the earlier 2026-09-26 graph bullets after the re-plan.** Low.
  - "The graph perf numbers come from a loose-object fixture": now measured. A commit load costs 3.4–4.8 µs packed against ~122 µs loose, and plain git and the jj CLI show the same split. 4.10 item 8 benches a `git gc`-packed copy next to the committed fixture.
  - "Every time-based mode needs every commit's timestamp": now 4.10 item 4. Loading them per call on request is recommended; a commit-id cache is its open question 1, with a measured trigger.
  - "What Epic 10 needs from the re-plans of 4.11 and 4.10": covered by 4.10 items 1–4 (parent count, Missing edges, `all_count`, anchors, timestamps) and 4.11 items 5–9 (input builder, priority, stability, kept defects, result view). Two gaps remain: its line "no duplicate parent edges (§2, V3)" under "Already fixed by the spike" is wrong (next bullet), and N has no owner (the bullet after).
  - "The PRD's graph FRs still describe the `jj log` lane model": FR-GR-1 / FR-GR-2 / FR-GR-5 get dated notes with the re-plan. Re-pointing FR-GR-4 / NFR-P-2 and `project-context.md:14` is 4.10 item 9.
  - "The CLI draws at most one missing-edge stub per node": moot once 4.12 lands. The topology drops the Missing target id, and the view draws one stub per node (10.4).
  - "No lane cap": about the pvigier lanes, which 4.12 proposes to remove. The design's packing has its own width: 10–12 lanes on the real repo's `all()`, 15–16 on jj's own history, 134–173 on the synthetic stress inputs. Whether the view needs horizontal compaction stays an Epic 10 question.
  - "`--limit` / `--reversed` … revisit trigger disappears": it did, because the windowing amendment was accepted. An "oldest first" view would be a layout option (4.11), not a jj pass-through.
  - `syntheticElided`: the re-plan's Epic 10 fixups stop sending it (10.5 item 2, 10.7 item 9), because the topology call has no synthetic nodes. What `ui.log-synthetic-elided-nodes` means for this view stays 10.4 design question (a).
- **The worker is one serial isolate for every open repo.** Low until measured.
  - Every handle's commands and the watcher events share one isolate (`packages/zanshin_core/lib/src/worker/zanshin_worker.dart:1674-1708`). A layout, a timestamped topology call on a loose store (~1.2 s at 10k) or any other long synchronous command delays everything queued behind it.
  - 4.11 item 9 measures a content page queued behind a layout and names a second `Isolate.spawn` layout isolate as the fallback.
  - **Follow-up:** if the measurement shows stalls that matter, decide between that second isolate and splitting long commands; the same question applies to other slow commands once real repos run in the app.
- **Zanshin never packs the git store, and loose commits load ~30× slower.** Low.
  - Measured 2026-09-26: 3.4–4.8 µs per commit load packed, ~122 µs loose.
  - jj-lib writes new objects loose. Neither jj-lib nor Zanshin runs `git gc` / `jj util gc`, and git's own auto-gc runs only from git commands (e.g. a `git fetch` subprocess).
  - A repo worked only through Zanshin therefore accumulates loose commits. That slows content pages and every timestamped layout (4.10 item 4), and it is one trigger for 4.10's option (c).
  - **Follow-up:** measure on a long-lived, Zanshin-only repo. `jj util gc` parity would be an Epic 9 verb, not a background job.
- **`empty` on merge commits dominates content pages.** Low.
  - `Commit::is_empty` first asks jj's changed-path index (jj-lib 0.44.0 `commit.rs:160-165`). Only when that index does not cover the commit does it merge the parent trees of a merge: 0.78 ms per merge, measured without one.
  - On the real repo that is 115 ms of today's 163 ms `collect_lanes(all())`. The CLI's default `jj log` template pays the same (138 ms).
  - `large-10k` has one merge, so fixture numbers hide this.
  - **Follow-up:** tune 10.11's page and buffer size on a real repo, not on the fixtures, and measure a content page with a changed-path index present (4.10 item 8). Building one is an Epic 9 verb for CLI parity (`jj debug index-changed-paths`), never a background job.
  - **2026-10-31, Ralph:** the tuning moves to Story 10.12 (its real `content` call), measured on a copy of the real 1.4k repo kept outside git and on a packed `large-10k`; recorded in epics.md Story 10.12 item 7.
  - **2026-11-01, Story 10.12:** measured on medium-1k and large-10k, loose and packed, with and without the changed-path index: every content page stays under one frame (300 ids on loose 10k included), so 10.11's page and buffer stay (commit 6b9feacb, numbers in spec-10-12-adopt-backend-layout.md); left: the copy of the real 1.4k repo — its location is Ralph's.
- **Real-repo data stays out of git.** None; a standing rule.
  - The 2026-09-26 real-repo dumps, metadata sidecars (descriptions, authors, bookmarks) and layout outputs live outside the repository.
  - The spike's `.gitignore` covers `/inputs/`, `/outputs/` and `/viewer/data/`.
  - 4.10's and 4.12's benches accept a local repo path and record only node counts and timings.
  - Any new tool that writes real-repo data writes it to a gitignored path or outside the repo.

## Surfaced 2026-09-26 while reviewing the spike viewer: lane order, Free's day axis, jumps and the minimap (console session, Ralph)

_Ralph used the spike viewer (`spikes/graph-layout-ab/viewer/`) on a copy of the real 1.4k-commit repo, kept outside the repo. He asked for four things: a lane order that wastes less space, a day axis in Free, go-to-commit (were jumps tested?) and a minimap for big repos (and how it performs). His current preference is Free, tentatively. The spike built or measured all four the same day. The stories were updated on 2026-09-27: 4.11 items 1, 2 and 11, its Tests and Non-goals, and open questions 8–9; 4.12 item 6; 10.1 item 3; 10.2 items 2 and 9; 10.5 items 2 and 6; 10.6 item 11 and design question (d); 10.13's status note and item 6; and the new Story 10.16. The items below fall outside those updates:_

- **Free's day buckets need a spike change before 4.11's goldens, if 4.11 open question 9 takes them.** Medium; it decides whether goldens, recordings and the product agree on Free's gutter.
  - The viewer computes each node's clamped day itself, from the timestamps in its bundle. Neither spike implementation emits buckets in `free`, so the proposal has no reference output yet.
  - **Follow-up:** once Ralph accepts it, write dated amendments:
    - SPEC §2: `utc_offset_min` is read in free too;
    - SPEC §3: buckets in free, one `day` bucket per local day of T, the root in none, `start` / `end` in 1/U units;
    - SPEC §7.3 I5: today "`[]` outside `time`". A free row can hold two days, so their ranges may share a row.

    Implement them in `dart/` and in the Rust reference so that byte identity still holds, extend `tools/compare.mjs`'s I5 check and `tools/fuzz.mjs`, and re-bundle the viewer from the engine's buckets.
- **With Free as the default, every layout loads every timestamp.** Low; it weighs on 4.10 open question 1. **Free became the default on 2026-09-27 (Ralph)**, so this now applies; 10.13's default is decided, and 4.10's cache question remains.
  - Compact needs no timestamps; Time and Free need all of them before layout (4.10 item 4).
  - The default view would pay that on every operation, and Free's buses behind cards (D8; 11–15 horizontal runs on the real `all()`) would become a default-view issue.
  - **Follow-up:** decide 4.10's cache question together with 10.13's default.
- **Viewer-only details that no story carries.** None; a record.
  - Time's bucket labels and the cards' dates are not localised in the viewer (`?lang=` covers Free's gutter only). 10.2 design question (c) decides for both. (2026-09-27: Time is dropped, and (c) is settled for now: localisable labels, English by default. The app-wide language question is in the next section.)
  - The viewer's merge glyph means "≥ 2 graph edges", a proxy, because its input lacks the parent count. 4.10 item 1's exact `parent_count` fixes that in the product.
  - Mode switches in the viewer keep the card nearest the centre in place; the product re-centres on @ (10.5).
  - The viewer's jump and minimap numbers were taken while another agent's Dart work ran on the same machine (about ±0.5 ms of noise), and its minimap raster ran on the page's main thread. 10.6 item 11 and 10.16 re-measure in Flutter.

## Surfaced 2026-09-27 while recording Ralph's product decisions after the spike viewer (console session, Ralph)

_Ralph decided which layout modes and lane orders the product keeps: Free by default plus Compact, and the `compact` order by default plus greedy; Time, Time+gaps and `optimized` are dropped. He kept three viewer details as intended deviations from the design (crossing gaps always on, content fading under the gutter, the pinned current date) and asked for every edge to leave a card's top at the centre. The stories were updated the same day: the Epic 10 header ("Product decisions 2026-09-27") and the Epic List entries of Epics 4 and 10; 4.10's motivation, item 4 and open question 1; 4.11 (a dated note, its motivation, items 2, 8 and 11, its Tests, open questions 3, 4, 7 and 8); 10.1 items 1–4, 10 and 13; 10.2; 10.3 item 13 and design question (b); 10.4 items 1, 4, 10 and 11, its design status and witnesses; 10.5 items 2 and 3 and a witness; 10.7 item 3, design questions (f) and (h) and a witness; 10.11; 10.12 item 3; 10.13 (item 5 and a dated outcome; closed as done on that outcome, Claude's call, while a Flutter confirmation stays Ralph's); and 10.16 item 6 and design questions (c) and (f). The items below fall outside those stories:_

- **Status of the earlier 2026-09-26 graph bullets after the decisions.** None; a record.
  - "Every time-based mode needs every commit's timestamp before layout": the product is not Compact-only, so it now applies to the default view, Free; 4.10 open question 1 weighs more.
  - "4.11, modes": the product exposes `free` and `compact`; 4.11's dated note proposes porting only these (Ralph to confirm).
  - "free-mode buses passing behind cards …, if free mode ships": free ships as the default, so this is a default-view issue (4.11 open question 4).
  - "lane-order stability across reloads (SPEC §11.5)", with "Min. crossings" global: `optimized` is dropped; `compact`'s stability is SPEC §11.6 and 4.11 open question 8.
- **The spike viewer keeps what the product dropped.** None; a record.
  - It still offers Time, Time+gaps, the `optimized` order and the crossing-gap toggle, and it draws the branch-off side exit (Ralph: record the top-centre exit, do not update the viewer).
  - Its screenshots and `tools/lane-metrics.mjs`'s drawn crossing counts are side-exit numbers.
- **The design export does not show the deviations.** None; a record. They live in epics.md's Epic 10 header, not in `JJ Desktop Client.html`; a later design revision may adopt them.

## Surfaced 2026-09-28 while folding the design update into Epic 10: commit stacks and hover callouts (console session, Ralph)

_Ralph re-downloaded the Claude Design export (`a399daf`). It adds a callout beside a hovered card, hover-only quick actions, the bookmark popover beside the card, and commit stacks: linear runs collapse into one card with a popover, and a toolbar switch turns the grouping on and off. Ralph decided that a stack toggle never moves a column (the design re-packs the lanes) while the graph may compact vertically, that the callout's stats row is not planned, and that the design is inspiration rather than a 1:1 template. The stories were updated the same day: the Epic 10 header ("Design update 2026-09-28", prototype defects 17–20, the amended "Design status" house rule) and the Epic List entries of Epics 4 and 10; new Stories 4.13 and 10.17; dated notes in 4.10, 4.11, 10.1, 10.3, 10.5, 10.6, 10.7, 10.10, 10.11, 10.12, 10.15 and 10.16; PRD FR-GR-1. The items below fall outside those stories:_

- **The callout's stats row (A/M/D file counts, +/− lines).** Not planned, maybe never. Ralph: not that important for now, maybe we just don't build it.
  - File counts need a tree diff per commit. `show()`'s `fileChanges` (Story 9.6) has them, but `show()` snapshots on every call, which is too expensive per hover; an op-pinned summary call would be new backend work.
  - No API provides line counts (10.8 already lists line statistics as a backend gap; Epic 5).
  - The mock fakes the file counts from the line counts (`fileCounts`, GV:454-459 at `a399daf`).
  - **Follow-up:** only if Ralph asks. Then a backend story for an op-pinned diff summary, and 10.6's callout gains the row.
- **The spike's JS oracle reads the live design folder.** Medium, because the drift is silent. `spikes/graph-layout-ab/tools/design-input.mjs:27` evaluates the current `graph-data.js`, which now has 36 commits. SPEC §7.2's expected results (π = [0, 2, 3, 1]; free rows 209 / 377 with 4 lanes), Epic 10's prototype defect 15 ("13 of the 22 commits") and 10.1 item 13's CLI-faithful variant were all derived on the 22-commit sample.
  - **Follow-up:** pin the oracle to the sample of `57f259c` (a copy under the spike, or `git show`) before 4.11's goldens are generated (4.11's dated note). 4.13 uses the 36-commit sample for its run-rule oracle.
  - **Resolved 2026-09-30** (console session): `tools/design-source.mjs` pins the export at `57f259c`, and `design-input.mjs`, `js_oracle.mjs` and `viewer-bundle.mjs` read it with `git show`, never the live folder. The regenerated inputs are byte-identical, and the oracle passes again with SPEC §7.2's expectations. It had failed its staleness check since `a399daf`. Another export converts with `--rev <commit>` (SPEC §7.2's dated note).
- **8 new icons in the export.** — **SUPERSEDED 2026-10-14 → Story 11.1 item 11** (the icon rule: the design system has 48 SVGs plus 17 inline glyphs, and `app/assets/icons/svg/` lacks 11; one mechanism, SVG recommended, so nothing is added to the icon font). Original entry: Low. `icons/ui/` has abandon, bookmark, bookmark-filled, describe, squash, stack-collapse, stacked-on and working-copy-at, which `app/assets/icons/svg/` lacks. The prototype does not use `stacked-on` yet.
  - **Follow-up:** the story that first draws one copies it into `app/assets/icons/svg/` and the `ZI` mapping (`app/lib/src/shared/widgets/zanshin_icon.dart`); Ralph adds it to the icon font.
- **`rive/` is back in the export.** None; a record. The re-download restores `rive/` (the Nami wave SVG, its README and `nami_wave.dart`), which `57f259c`'s re-download had dropped. It belongs to the splash, not the graph.
- **Old design citations.** None; a record. GV and GC citations written before 2026-09-28 refer to `57f259c`; from GV:225 on they no longer match the current file. The Epic 10 header says so; the stories are not rewritten.

## Surfaced 2026-09-28 while testing AI titles for commit stacks (console session, Ralph)

_Ralph asked whether an AI could name what a collapsed stack contains, instead of 10.17's newest subject. Claude compared the options (only Apple's on-device model fits PRD §5.3) and ran a spike on a real 1.4k-commit client repo (`spikes/stack-titles/`). Ralph put the idea in the backlog as Story 10.18 without deciding; he wants to think it over. The items below fall outside that story:_

- **Stacks barely occur in the default view.** Low; a record for 10.17's priority and the default of 10.7's "Group stacks" switch.
  - On the tested repo, the default `jj log` revset (12 commits) formed no stack. All 103 came from `all()`, and all were immutable. Runs of mutable ancestors of @ start expanded anyway (4.13 item 2).
  - There, stacks are a history-browsing feature. The spike computes the default view's elided edges without jj's transitive pruning, so its count is a lower bound.
- **The spike's reports hold client data.** None; a record. A report lists the tested repo's subjects, change ids and author names. `spikes/stack-titles/.gitignore` keeps `out/` and `build/` out of Git; never commit a report.

## Surfaced 2026-09-30 while checking commit stacks against jj's elided revisions (console session, Ralph)

_Ralph asked whether the commit stacks account for the "(elided revisions)" gaps that `jj log` shows. They do. jj-lib yields only Direct, Indirect and Missing edges; the synthetic "(elided revisions)" row exists only in the CLI (`cli/src/commands/log.rs:246-325` at v0.44.0). 4.13's run rule already breaks every run at a gap, because a member needs a Direct parent edge and an Indirect child edge counts as a fork. The run-rule oracle, however, never reached a gap, because the design sample has no Indirect edge. The same day, 4.13's Tests gained hand-built gap cases, and its generator gained the gap kinds. The items below fall outside that story:_

- **The gap has no designed look next to stacks.** Medium, for 10.4 and 10.17. The export draws Indirect edges dashed and a Missing parent as a "~ N elided" stub. It never shows:
  - a stack beside a gap;
  - a single card left between two stacks by a gap;
  - several dashed edges from one single-parent card;
  - the @ lineage through a gap.

  Its `groupStacks` also counts only Direct children (GV:232 at `a399daf`), unlike 4.13.
  - **Follow-up:** Claude wrote Ralph a prompt for Claude Design. It asks for this case, for sample data that contains it, and for the stub position of 10.4 design question (b). A new export folds into 10.4 (design questions (a) and (b)) and 10.17.
  - **Resolved 2026-09-30** (export `e243dd2`). The export shows all four cases, and its sample contains them (52 commits). Its `groupStacks` now counts children behind a gap (GV:264-276). The export answered 10.4's design questions (a)–(c), and the gap work became Story 10.19 (the Epic 10 header, "Design update 2026-09-30").

## Surfaced 2026-09-30 while folding the gaps study and the animation showcase into Epic 10 (console session, Ralph)

_Ralph re-downloaded the Claude Design export (`e243dd2`). It adds a study of hidden history (three marker families, a hover callout, a toolbar legend, "Show in all()", the gap cases in the sample) and an animation playground. Ralph picked marker family B (`//`), no counts, a 24 px spacing rule and his animation values. His line-behind-card finding turned out to be the Time layout's defect 3. The stories were updated the same day: the Epic 10 header ("Design update 2026-09-30", prototype defects 21–24, amendments to 3, 4 and 17, behaviours (iv)–(v)) and the Epic List entry of Epic 10; new Stories 10.19 and 10.20; dated notes in 4.13, 10.1, 10.3, 10.4, 10.5, 10.6, 10.7, 10.12 and 10.17. The items below fall outside those stories:_

- **The spike's design-input tool cannot read the new export.** Medium: it blocks the planned recordings.
  - `spikes/graph-layout-ab/tools/design-input.mjs` extracts `computeLayout` from the live `graph-view.jsx`. That function now calls `window.placeGapMarkers` from `graph-gaps.jsx`, which the tool does not load.
  - Checked on 2026-09-30 by importing the tool, read-only: both revsets throw "window.placeGapMarkers is not a function".
  - The drift that the 2026-09-28 item warned about ("The spike's JS oracle reads the live design folder") is no longer silent.
  - The tool also records at most one Missing entry per node (`x.elided > 0`, :75), while the new walk keeps one per Missing parent.
  - **Follow-up:** pin 4.11's oracle to `57f259c`, as planned on 2026-09-28. For 10.19's `e243dd2` recordings (10.1 item 13), the tool loads `placeGapMarkers` from `graph-gaps.jsx` or stubs it, and emits one Missing entry per Missing parent.
  - **Resolved 2026-09-30** (the same session, at Ralph's request).
    - The pin: see the 2026-09-28 item.
    - `node tools/design-input.mjs --rev e243dd2` writes `inputs/design-e243dd2-{default,all}.json`. A no-op stands in for `placeGapMarkers` (its markers are drawing only), and there is one Missing entry per Missing parent.
    - Result: the default revset has 35 nodes with 4 Indirect and 2 Missing edges, the design's 5 gaps; `all()` has 52 nodes.
    - `viewer-bundle.mjs` reads the card content of a `design-<commit>-*` input at that commit.
- **Edges behind cards stay open.** Low; a record.
  - Ralph's finding was Time's defect 3, which is moot.
  - The product keeps two cases where an edge passes behind a card: blocked merges (prototype defect 2, SPEC §11.4) and buses in Free (SPEC D8, 4.11 open question 4).
  - 10.19's spacing rule keeps markers off cards, but not lines.
  - **Follow-up:** those two open questions, whenever Ralph takes them up.
- **10.20's limits are untested proposals.** Low.
  - The duration cap (1.5 s), the count limit (30 arriving cards in view) and the trigger set (every reload with a new operation, external `jj` included) were accepted without being tried on real data.
  - **Follow-up:** tune them in the demo host with the slow-motion switch when 10.20 is built.
  - **2026-11-01, Story 10.20 (spec-10-20-graph-animations, commit 6d9b21e6): partly done.** The cap and the count limit are moot (dropped by the 2026-10-14 note: fixed durations); the trigger set is built and pinned by tests; Widgetbook Graph / Viewport / Operation hosts the TimeDilation tuning. Left: Ralph's by-eye tuning on real data.

## Surfaced in Story 4.10 (bmad-build-auto, 2026-09-30)

_The spec (`spec-4-10-graph-topology-content-split-op-pinned.md`) carries the first three items in its `deferred:` list (two decisions for Ralph and the gap the run left open); the fourth is a record. Numbers: its § Measurements (the bench's second run, 2026-10-01)._

- **Option (c)'s trigger is met at 10k packed — decision for Ralph.** Medium.
  - The decision (OQ 1 = (b)) says: adopt the per-handle timestamp cache when a first timestamped topology call exceeds ~50 ms on a packed store, or loose commits accumulate.
  - Measured: the FIRST `graph_topology(all(), with_timestamps)` call on a fresh handle is 53 ms (median) on `large-10k` packed, of which ~31 ms are the commit loads; 105 ms on `medium` and ~1.04 s on `large-10k` as committed (every object loose). A repeat call on a reused handle costs the same. Zanshin never packs, so a repo that only Zanshin writes accumulates loose commits.
  - **Follow-up:** Ralph decides whether (c) (a commit id → timestamp cache on `zanshin_jj::Repo`, with its ADR-0002 Addendum clause and bound) or (d) (a Dart-side cache in the worker) is built now, or whether 10k packed at 53 ms stays acceptable. Nothing in 4.10 depends on it.
- **No real-repo numbers.** Low.
  - The bench measures the committed fixtures and a packed copy of `large-10k`; the optional local real repo needs a path (decisions-review-4-10-to-4-13.md, "Not done unattended").
  - **Follow-up:** run the bench against a copy of one of Ralph's repos if the fixture numbers are not convincing — never against the live repo, since the topology call snapshots.
- **A changed-path index has no measurable effect on the fixtures.** Low; a record.
  - Within noise: 5 samples per row, and several index rows are slower than their no-index rows. The fixtures' one octopus merge merges tiny trees, so `empty`'s tree merge is cheap there. The 0.78 ms per merge measured on the real repo (2026-09-26) is where the index would pay.
  - **Follow-up:** none; building the index is the user's `jj debug index-changed-paths`, not a Zanshin decision.

## Surfaced in Story 4.12 (bmad-build-auto, 2026-10-01)

_The spec (`spec-4-12-graph-topology-wire-lazy-dart-view.md`) carries all three items in its `deferred:` list. Numbers: its § Measurements._

- **No real-repo wire numbers.** Low.
  - `crates/zanshin-ffi/benches/graph_wire.rs` and `packages/zanshin_core/benchmark/graph_wire.dart` measure `medium` loose, `large-10k` loose, a `git gc`-packed copy of `large-10k` and a 100k synthetic topology only; the optional local real repo needs a path to one of Ralph's repos (decisions-review-4-10-to-4-13.md, "Not done unattended").
  - **Follow-up:** run both against a COPY of a real repo (`cargo bench -p zanshin-ffi --bench graph_wire` takes its stores from the fixtures — point the Dart one at the copy: `dart run benchmark/graph_wire.dart <copy>`) — never against the live repo, since the topology call snapshots.
- **`graph_ids_test.dart`'s `large-10k` case costs ~80–90 s of the `zanshin_core` suite.** Low.
  - The id-encoding pin compares every node's formatted ids with the display strings `show(revset: 'all()')` returns, as the spec prescribes; `show` computes every commit's file changes, ~80 s for the 10k fixture's loose store (release cdylib). The test's timeout is 10 minutes for the coverage-instrumented run. `tiny` and `medium` take ~1 s together.
  - **Follow-up:** if the gate time bites, drop the 10k case (medium already covers 1,002 ids of both alphabets) or pin the ids against a cheaper Rust display source — not a test-only extern (the spec forbids one).

## Surfaced in Story 4.11 (bmad-build-auto, 2026-10-01)

_The spec (`spec-4-11-dart-layout-engine-worker-isolate.md`) carries all six items in its `deferred:` list. Numbers: its § Measurements._

- **The "Manual check, once" is open — needs Ralph at a running Zanshin.** Medium.
  - Story 4.11's manual check: `flutter run` on Zanshin, edit `freeGap` and one tunable `const` (e.g. `compactGravity`) in `packages/zanshin_core/lib/src/graph_layout/`, hot reload, and a debug relayout must use the new code and value. Not doable unattended.
  - The engine keeps every tunable a `const` or a request parameter (no `static`/top-level `final`), which is what hot reload needs; the relayout trigger is 10.12's reassemble hook.
  - **Follow-up:** run the check once 10.12 wires a layout into the app (or with a debug button).
- **No real-repo dumps or numbers.** Low.
  - Measured: the committed fixtures, a `git gc`-packed copy of `large-10k`, the spike's synthetic inputs. The optional real repo needs a path (decisions-review-4-10-to-4-13.md, "Not done unattended").
  - **Follow-up:** `gen-inputs dump --repo <copy> --revset <expr> --out <file>` (spike `rust-inputs/`), then `graph_layout_cli bench` on the file and `dart run benchmark/graph_layout_occupancy.dart` pointed at the copy — never at the live repo, since the topology call snapshots.
- **A layout on a loose store blocks the worker for its timestamps (~1.2 s at 10k).** Low; a record.
  - Occupancy: a 60-id content page queued behind `graphLayout(free, compact)` returns after 1.24 s on `large-10k` loose, 59 ms packed; behind the timestamped topology call alone 1.23 s / 58 ms. The layout itself (builder, engine, grid, copy) adds ~1.3 ms packed.
  - **Follow-up:** none in the engine. It is 4.10's open timestamp-cache decision (option (c)/(d), "Surfaced in Story 4.10") and 10.5's coalescing; a second layout isolate stays unjustified by these numbers.
- **`test/worker/graph_layout_test.dart`'s large-10k `free` case costs ~20 s of the `zanshin_core` suite.** Low.
  - The first timestamped topology call on the freshly extracted loose fixture took ~20 s (cold object reads); the three other `large-all` layouts ~0.5–2 s. One extraction and one worker per fixture (`setUpAll`); timeout 10 minutes for the coverage run.
  - **Follow-up:** if the gate time bites, keep `large-all` to its `compact` cases (no timestamps) and leave `free` at 10k to the CLI differential, which already covers it.
- **`project-context.md` has no rules for the new layout engine.** Low; found by the review pass.
  - The guardrails (no `.sort(` in `lib/src/graph_layout/`, tunables `const` or request parameters so hot reload works, engine-core import purity, every rule change = a dated `docs/graph-layout.md` amendment + `node tools/goldens.mjs`) and the goldens' home (`packages/zanshin_core/test/graph_layout/goldens/`, rewritten wholesale by the spike tool) live only in the spec, `epic-4-context.md` and `docs/graph-layout.md` §13; Story 4.13 starts from `project-context.md`.
  - **Follow-up:** Ralph decides whether `project-context.md` gains a short "graph layout engine" block (an agent-context edit, not done unattended).

## Surfaced in Story 4.13 (bmad-build-auto, 2026-10-01)

_The spec (`spec-4-13-commit-stacks-layout-engine.md`) carries every item in its `deferred:` list. Numbers: its § Measurements; decisions: `decisions-review-4-10-to-4-13.md` ### 4.13._

- **The design sample's compaction with the `compact` order is measured, not derived by hand.** Low.
  - By hand (and asserted): `compact` mode, greedy, every run collapsed — all 19 → 15, default 9 → 8 (the planning estimate 9 → 7 missed a binding column constraint at sxmtvqno). With the `compact` order the engine gives 19 → 16 and 9 → 8; the stack goldens pin those outputs, but no hand derivation backs them.
  - **Follow-up:** none needed unless a review wants the derivation.
- **A group of equal Y with a long δ = 0 chain costs quadratic passes.** Low; a record.
  - §4.8's level sweep repeats passes over a group of equal Y until nothing changes; the implementations alternate the direction, so a chain of δ = 0 constraints (`free` nodes less than a minute apart with no edge between them, or (C)'s merge terms) settles in a few passes unless it runs against both directions. Not seen on any fixture or synthetic input (the `stacks` phase is 0.3–0.45 ms on fixture-large-all and ~0.8–1.0 ms on synth-10k, ~9–11 ms on synth-100k); an `assert` holds the bound in tests.
  - **Follow-up:** a worklist per group if a real repo shows it.
- **The stacks path has no all-inputs differential.** Low.
  - The product engine equals the spike's Dart on the committed stack goldens (the design sample × 3 requests × 2 modes × 2 orders, 60 seeded fuzz cases × 4), and both pass the invariants; `tools/compare.mjs --core` still compares only stack-less outputs (stacks have no Rust reference).
  - **Follow-up:** give `compare.mjs --core` a `--stacks` pass over `tools/stacks.mjs facts` inputs if the engine's stack code changes again.
- **No real-repo numbers for stacks.** Low.
  - Measured on the committed fixtures and the spike's synthetic inputs with synthetic facts (`node tools/stacks.mjs facts`); a real repo needs a path.
  - **Follow-up:** dump a copy with the spike's `rust-inputs`, add facts, bench with `graph_layout_cli bench --stacks`.

## Surfaced 2026-10-08 while bumping jj-lib 0.44.0 → 0.46.0 (console session, Ralph)

_The bump absorbed the API churn inside `zanshin-jj` and ported the CLI behavior the new API forces (per-workspace Git HEAD, `jj git import` without the HEAD import, the non-colocated conversion's `import_head_commit`, colocation detected through `open_git_repo_at_workdir`, `ResolvedRevset::evaluate` for `at_operation()`, `untracked_remote_tags()` in the default `immutable_heads()`). These CLI 0.45/0.46 behavior changes need a public-API decision and were left at the v0.44.0 behavior:_

- **New CLI verbs since v0.44.0 recorded as stories** (2026-10-08, console session): `jj converge` (0.45) → Story 9.43 (product decision pending, Ralph); `jj file edit` / `jj file delete` (0.46) → Story 9.44 (**DONE 2026-10-25**, spec-9-44-file-edit-file-delete, commit ff4f515); `jj git colocation status|enable|disable`, per workspace since 0.46 → Story 9.45 (**DONE 2026-10-25**, spec-9-45-git-colocation-status-enable-disable, commit 53b5f87); `jj git push` to several remotes + `revsets.git-push` (0.46) → Story 9.20's addendum; the 0.46 `finish` location and the new verbs → Story 9.40's update.

## Surfaced 2026-10-14 while folding the floating client and its design system into Epics 10 and 11 (console session, Ralph)

_Ralph re-downloaded the Claude Design export (`e74ced3`): the reference is now `JJ Desktop Client Floating.html`, and a new design-system project sits in `_bmad-output/implementation-artifacts/design_system/` (synced through #9). He decided that the export wins where it explicitly changed a recorded decision, that motion follows the client's FLIP model, that the inspector, the card menu, the Bookmarks rail, the search and the Configurations dialog are built to the design, and that Claude now builds the whole Flutter UI (new Epic 11; Story 11.0 recorded the scope change). The stories were updated the same day: the Epic 10 header ("Design update 2026-10-14", decisions (a)–(g), prototype defects 25–76, amendments to defects 2, 8, 16, 17 and 21–23, the house rules Theme and Design-system sync), new Stories 4.14, 4.15, 9.48–9.50, 10.21–10.27 and 11.0–11.10, the refined 9.25, and dated notes in 4.11, 4.13, 5.1, 5.6, 9.15–9.17, 9.19, 9.31 and most Epic 10 stories. Six older entries above are marked as moved, moot or superseded. The items below fall outside those stories:_

### Graph layout and lines

- **Equal timestamps sort differently from the export.** Low; a record.
  - A rebase gives many commits the same committer time. GL orders ties by generation depth, priority and design index (GL:395); the engine orders them by index (D3; LE:324-329). Both keep parents first.
  - Only unrelated commits with identical timestamps can end up at different heights.
  - **Follow-up:** none.
- **The Animation Show Case is superseded.** None; a record.
  - AS stays in the export as a playground.
  - Its values are no longer planned (decision (c)): the 250 ms stack slide, the 1.8 px/ms tracing, the 600 ms leave with a 16 px blur and a 16 px rise.
  - **Follow-up:** none. 10.20's demo host keeps the slow-motion switch.
  - *(Resolved 2026-10-16: the demo host becomes the Widgetbook "Graph" folder, and the slow-motion switch is Widgetbook's TimeDilation addon (decision 16.30; Stories 10.1, 10.20, 11.11).)*
- **The design system's id-length rule disagrees with its card.** Low; a record.
  - DS readme.md:65 says change ids have 5 characters on cards.
  - DS ChangeCard and the client show 8 on detailed non-@ cards, and 5 on compact cards and on @ (DS components/graph/ChangeCard.jsx:25; GV:278).
  - **Follow-up:** the next design-system sync. 10.3 keeps 8/5.
- **The design system's legend chip is wider than the decided pill.** Low; a record.
  - DS components/graph/graph.css:22 gives the card's chip `max-width: calc(100% − 20px)`.
  - Decision (g) keeps W/2 − 34 px, painted above the edges (prototype defect 26).
  - **Follow-up:** mention it at the next design-system sync.
- **Nothing shows or sets the horizontal position.** Low.
  - The graph has no scrollbars (FC:18-19), and the minimap moves only vertically (GV:496-499).
  - Only a pan and the @ pill's left or right arrow reach a far column.
  - **Follow-up:** watch it on wide repos in the demo host; add a horizontal hint only if Ralph asks.

### Search

- **Path suggestions see only `@`'s files.** Low.
  - The design gives every mock commit the inspector's changed paths and indexes the paths and folders of all commits (SR:14-20, :94-107). So it also finds deleted and historical paths.
  - 10.21 lists the files of `@`, as the CLI's `jj log` completion does (`cli/src/complete.rs:1143-1152` @ v0.46.0). A typed path or glob still filters the whole history.
  - **Follow-up:** only if it is missed: a backend listing of changed paths over jj-lib's changed-path index (`src/default_index/changed_path.rs`; `files()` already reads it, `revset_engine.rs:1361-1371`).
- **Author suggestions come only from loaded content.** Low.
  - The design lists every author of the repository (SR:96-98, :131-137). Neither Zanshin nor the CLI has an author list.
  - "Authors containing “x”" and typed patterns still reach every author.
  - **Follow-up:** only if it is missed: an op-pinned distinct-author read. It loads every commit, like 4.10's timestamps.
- **Global configurations name one repository's paths and people.** Low.
  - Decision (g) keeps configurations and the default search global, as designed (RC:23, :40). A `files()` or author rule names one repository; in another it matches nothing.
  - A configuration chosen as the default search then opens other repositories on an empty graph, and ✕ leads back to it.
  - **Follow-up:** revisit after use. The options: per-repository configurations, or a default search per repository.
- **Design debris around the search.** None; a record for citations.
  - FC:68-72, :301 and :303 still style the retired `.gtb-select` inside the capsule.
  - AF:5 still describes SYNC #5's variant segment.
  - RC:2 and RC:116 describe the narrowing model that #6 removed.
  - The docked client (`JJ Desktop Client.html`) keeps a `RevsetSelect` with configurations and the docked dialog shell (RC:129-180). It is not the reference (`design/CLAUDE.md:3`).
  - **Follow-up:** none; a later export may clean them up.

### Actions, drag-and-drop and the toast

- **No non-drag path for rebase, bookmark moves and hunk moves.** Medium (accessibility).
  - The design moves changes, bookmarks, files and hunks only by drag, and the panel's "Rebase…" button is gone, so keyboard and VoiceOver users cannot rebase (10.10, 10.27, 10.15; GV:792-930; IN:193-206).
  - Deferred by decision (g). The bookmark popover's "Move to…" (10.15) is the one non-drag move.
  - **Follow-up:** a later story once Ralph wants it.
- **⌘Z works only while a toast is visible.** Low.
  - An app-wide Edit › Undo and Redo (⇧⌘Z = `jj redo`, 9.21) is not designed (GV:757-762; 10.23).
  - **Follow-up:** with 9.21, if Ralph wants a menu-bar Undo.
  - *(Resolved 2026-10-16: undo has three places (decision 16.7): the toast's Undo; ⌘Z and Edit › "Undo ‹action›" for Zanshin's own latest operation while it is still current, with ⇧⌘Z = `jj redo`; the Undo Timeline for older operations. Every undo ends in the toast "Undid ‹action› · Redo" (decision 16.46). The menu bar is the new Story 11.13; Redo needs 9.21.)*
- **The DS UI kit deviates from the client on drag-and-drop.** None; a record.
  - The kit rests 520 ms before the menu (the client: 260 ms), places the menu below the card first (the client: above), and binds ⌘Z always (the client: only while a toast is visible) (DS ui_kits/desktop/app.jsx:272, :305; GV:819, :842, :757-762).
  - **Follow-up:** the client is the reference; raise it at the next design-system sync.
  - *(Resolved 2026-10-16 for ⌘Z: the spec is now decision 16.7 (DS components/overlays/Toast.prompt.md:14), so neither the client's "only while a toast is visible" nor the kit's "always" holds; 11.13 builds it. The drop menu keeps 260 ms (decision (a4); the DS's `--delay-drop-menu` 520 is not adopted). The kit itself is still wrong; the 2026-10-16 section below records it among the DS leftovers.)*

### The inspector and the diff

- **jj prints no hunk-header symbol for Dart.** Low.
  - The design shows a symbol on Dart hunks (DF:14, :26). jj's symbol patterns have no Dart (`../jj` v0.46.0 `cli/src/source_symbol.rs:57-93`), so CLI parity shows none.
  - **Follow-up:** none in Zanshin: a Zanshin-only pattern would diverge from the CLI, and an upstream pattern arrives with a pin bump.
- **Line-level selection inside a hunk.** Low.
  - jj's builtin editor toggles single lines (scm-record); the design selects whole hunks. 9.50's ranges could express single lines.
  - **Follow-up:** a later story, if Ralph wants it.
- **Conflicted files have no designed diff view.** Low.
  - `jj diff` materializes conflict markers into the diff text (`cli/src/diff_util.rs:1884`); the design shows only the "Conflict" flag (IN:233).
  - **Follow-up:** 10.24 shows jj's text; a designed conflict view comes with 9.17's `resolve`.
  - **2026-10-24, Story 9.17:** `Repo::resolve_list` / `zanshin_resolve_list` / `RepoHandle.resolveList` give each conflicted file its sides and base hunk by hunk (`ConflictedFile.hunks`, `jj_lib::files::merge_hunks` terms in `Merge` order) plus labels and whether `resolve` can take it (commit aeefd82); left: the designed conflict view itself (Epic 10/11 UI work) and 10.24's jj-text display.
  - **2026-11-01, Story 10.24:** partly done (commit 6b6b2e66) — the inspector's diff shows a conflicted file's hunks as the backend materializes them (jj's conflict-marker text, `crates/zanshin-jj/src/hunks.rs:362`); left: the designed conflict view with 9.17's `resolve`.
- **No commit affordance on an empty @.** Low.
  - The composer needs files on @ (IN:177). `jj commit -m` on an empty @ is `describe` plus `new` in one operation (`cli/src/commands/commit.rs:35-36`).
  - **Follow-up:** Ralph decides whether 10.25 shows the composer on an empty @ (Claude's proposal: no; describe and "New change" cover it, in two operations).
  - **2026-11-02, Ralph:** no composer on an empty @ — the title and "New change" already do it (two operations instead of one is fine). Decided; 10.25 is built so.
- **The docked client's command palette and help button are gone.** None; a record.
  - The old status bar advertised a ⌘K palette, and the window had a "?" button (APP@e243dd2:972, :2492).
  - The floating client has neither, and no story plans them.

### The design system

- **macOS never reports Reduce motion to Flutter.** Medium: every reduce-motion rule in Epic 10 (10.6 item 12, 10.17, 10.19, 10.20) and the splash (`app/lib/src/features/bootstrap/splash_card.dart:54`) is inert on macOS today.
  - Only the iOS embedder sets the flag (`engine/src/flutter/shell/platform/darwin/ios/framework/Source/AccessibilityFeatures.swift`). Nothing under `darwin/macos` or `darwin/common` calls `FlutterEngineUpdateAccessibilityFeatures` (checked in the local SDK checkout `flutter-3.47-candidate.0`, 2026-10-14).
  - Reduce transparency has no Flutter flag at all.
  - **Follow-up:** 11.1 item 7 feeds `MediaQuery.disableAnimations` from `zanshin_shell`, and 11.2 reads `reduceTransparency` from the same place. An upstream Flutter issue only if Ralph wants one.
- **The DS icon files lost `currentColor`.** Low.
  - 46 of the 48 SVGs in `DS assets/icons/ui/`, and all 46 in `design/icons/ui/`, stroke with `#000` and embed a C2PA manifest of about 7.8 KB. Only `change.svg` and `description.svg` keep `currentColor`.
  - `DS components/brand/Icon.jsx:4-72` holds the same geometry with `currentColor`. `ZanshinIcon`'s srcIn tint hides the difference; an icon-font generator or an untinted `SvgPicture` would not.
  - **Follow-up:** 11.1's icon rule copies from `Icon.jsx`. Ask Claude Design to keep `currentColor` only if Ralph wants the files themselves fixed.
  - *(Resolved 2026-10-16: in the DS downloaded 2026-10-16 every glyph is a file with `currentColor`, 58 of them (DS readme.md:344, :350). The app copies the files themselves, stripped of `<metadata>` and `xmlns:c2pa`, into a precompiled SVG pipeline with an `IconRegistry`, and the gate checks their bytes (decisions 16.6, 16.32, 16.33; 11.1 item 11 as amended 2026-10-16).)*
- **Some component values have no token.** Low.
  - `DS readme.md:90` lists radius 13 for glass menus, and `DS components/menus/menus.css:18`, `:36` use it, but `DS tokens/effects.css:5-17` has no such token.
  - The radii 4.5, 5 and 7, the glass field well rgba(8,10,22,.45) and the gold primary's mixes are literals too (`DS components/forms/forms.css:31`, `:38`, `:45-46`; `DS components/graph/graph.css:51`, `:97`; `DS components/actions/actions.css:8-12`).
  - **Follow-up:** 11.1 names them in the token layer, marked as untokenised; the parity test cannot cover them. A DS sync request if Ralph wants them tokenised.
  - *(Resolved 2026-10-16: the DS's design review tokenised them: one radius scale with `--radius-tag` 5, `--radius-chip` 7, `--radius-well` 12 and `--radius-popover` 13 (DS readme.md:321); every mix a control uses is a fixed token, such as `--primary-action` (DS readme.md:298); literal colours became tokens such as `--seg-inset-bg` and `--field-bg` (DS readme.md:286, part C). 11.1's 2026-10-16 note takes them as tokens.)*
- **The dialog entrance differs between the DS and the client.** Low.
  - The DS's `Dialog` enters with `zs-pop` in 160 ms (`DS components/surfaces/surfaces.css:28`).
  - The client's Settings and Configurations dialogs use `gset-in` in 240 ms (`STC:28`, `FC:271`), and so does the DS's own `RevsetDialog` (`DS components/search/search.css:99`). There is no duration token for it.
  - **Follow-up:** 11.2 uses 240 ms (Claude's proposal). The next DS sync can align `Dialog`.
  - *(Resolved 2026-10-16: the DS unified the entrance to `--dur-dialog` 220 ms for Dialog, Settings and Configurations (DS readme.md:302; DS tokens/motion.css:32), and 11.2 uses 220 (its 2026-10-16 note). The only sheets left are ConfirmDialog and Push (decision 16.17); Settings, Projects and Configurations are windows now, with no entrance (decisions 16.13, 16.19; DS readme.md:90).)*
- **The dot grid survives in the DS.** None; a record.
  - `--grid-dot` (`DS tokens/colors.css:38`, `:70`), `--grid-step` (`DS tokens/spacing.css:19`) and `.zs-dots` (`DS components/base.css:7`) remain, although the floating client dropped the grid (`FC:20`; `DS readme.md:84`).
  - **Follow-up:** the token layer carries them for the parity test only; nothing paints them.
  - *(Resolved 2026-10-16: the DS removed `--grid-dot`, `--grid-step` and `.zs-dots` (DS readme.md:327).)*
- **The shadow names are crossed.** Low.
  - `--shadow-popover` is the context menu's shadow (`DS components/menus/menus.css:2`), while `--shadow-menu` belongs to popovers and glass menus (`DS components/surfaces/surfaces.css:10`; `DS components/menus/menus.css:36`).
  - `DS guidelines/elevation.html:11` labels them that way; `DS readme.md:94` calls the latter "menus".
  - **Follow-up:** 11.1 names the Flutter shadows by role (context menu, popover, callout, dialog) and keeps the CSS name beside each.
  - *(Resolved 2026-10-16: one menu material for every menu, popover, callout and the peek: 13 px on `--fl-sheen` over `--fl-bg-solid`, 1 px `--fl-border`, `--shadow-menu`; `--shadow-popover`, `--shadow-callout` and `--bg-elevated` are retired (DS readme.md:90, :284, :322). 11.2 builds it (its 2026-10-16 note).)*
- **`nami_loader_pulse.json` is not in the app.** None; a record.
  - `DS assets/motion/` and `design/lottie/` have it. `app/assets/lottie/` has the other two loaders, byte-identical to the DS's.
  - **Follow-up:** the story that first shows the pulse loader copies it.
- **The app icon is an older Nami variant.** Low.
  - The app uses `app/macos/Runner/NamiIndigo.icon` (`ASSETCATALOG_COMPILER_APPICON_NAME = NamiIndigo` in `app/macos/Runner.xcodeproj/project.pbxproj`). It has one `waves.svg` layer on a Display P3 gradient, with translucency .5.
  - The DS's bundle has three wave layers, #f4cf80, #dca85b and #b58346, on #1d2540 → #131831 (`DS assets/app-icon/README.txt`). Its `icon.json` uses a hand-written schema (angle and stops), not Icon Composer's, so it cannot be dropped in as it is.
  - **Follow-up:** 11.10 item 6 re-authors the bundle with the three layers in Icon Composer's format. Ralph checks it in the Dock.
  - **2026-10-30, Story 11.10:** `NamiIndigo.icon` re-authored in Icon Composer's schema with Wave-Top/Mid/Bottom stroked in their golds (no solid fills, which render crescents), compiled and rendered with actool (commit 9a7f3c6); left: Ralph's check in the Dock.
- **DS prompt examples show retired parts.** Low.
  - `DS components/surfaces/Island.prompt.md:5` still uses `CommandField`, retired in syncs #5 and #6.
  - `DS components/surfaces/Popover.prompt.md:6` offers the Layout "Compact, Time"; Time is gone since #7.
  - **Follow-up:** mention it with the next DS sync. Stories cite the components' code, not these examples.
  - *(Resolved 2026-10-16: the DS fixed `Island.prompt.md` (GraphSearch, not CommandField) and `Popover.prompt.md` (Free · Compact, not Time) (DS readme.md:303).)*

## Surfaced 2026-10-16 while validating the design-system rounds 1–3 and folding them into Epics 9–11 (console session, Ralph)

_Ralph re-downloaded the design-system project twice (rounds 2 and 3; the DS readme still says "Synced through #9") and validated each round against the stories (V1 = `_bmad-output/initiative-zanshin/research/design-system-validation-2026-10-15.md`, V2 = `…-round-2-2026-10-16.md`, V3 = `…-round-3-2026-10-16.md`; RC = `technical-ui-controls-yaru-material-custom-and-macos-accents-research-2026-10-15.md`). On 2026-10-16 he accepted every recommendation of the three reports, Claude's proposals included ("mit deinen Vorschlägen"). The stories were updated the same day: the decisions 16.1–16.47 in the Epic 11 header, a "Design update 2026-10-16" in the Epic List and the Epic 10 header (with the new house rule Commands), new Stories 11.11 (Zs control library, Widgetbook catalogue, Marionette), 11.12 (window foundation) and 11.13 (menu bar and shortcuts), and dated notes in 9.20, 9.21, 9.23, 9.32, most Epic 10 stories and 11.1–11.10. `DS <path>:<line>` below refers to the DS downloaded 2026-10-16 (round 3). Ten entries of the 2026-10-14 section and one older entry above are marked resolved. The items below fall outside those stories:_

### The design system and its process

- **A change log for the next Claude Design round.** Low; not sent, not in the accepted scope.
  - V3 §7 proposes: commit each download as its own commit; the DS readme holds only the current state plus an OPEN section; a `CHANGELOG.md` with rounds R1…Rn and their delivery dates; the prompts number rounds instead of dating them; a #10 entry in `DESIGN-SYSTEM-SYNC.md`.
  - The DS dates its own rounds differently from this file ("RUNDE 2026-10-16", "RUNDE 2026-10-17"; DS readme.md:260, :227). Commit `b49a5cd` records the 2026-10-16 download and is the anchor for the citations dated 2026-10-16 (Epic 10 header, "The reference").
  - **Follow-up:** Ralph decides whether to send it with the next round. `dsSyncedThrough` stays 9 until the DS records #10.
- **DS doc leftovers deliberately not sent back.** None; a record. The stories carry the decided behaviour, and tokens and CSS win over the DS's prose and cards (V2 §4).
  - GraphSearch.prompt.md:15 (the pill; 10.21 follows rule A2, DS readme.md:140); StaleNotice.prompt.md:9 `--warn` and :11 "· Undo" (no Undo after `update-stale`, decision 16.28); Icon.prompt.md:13 (the rx rule); surfaces.card.html:34 (⌘, on the Appearance row; decision 16.14 shows none); settings.card.html (the 18 px sheet; Settings is a window); Window.prompt.md:14, :17, :18 ("both float above", two windows).
  - readme.md:183 (stale track hover and measurements); readme.md:153 ("8 tokens"; a family has 11); readme.md:104's token list lacks `--delay-resize`; readme.md:163 (the yellow ΔE); readme.md:189, :194; tokens/spacing.css:41.
  - The UI kit: ⌘W over the Push sheet, ⌥⌘L unwired, ⌘Z walking the history (the spec is decision 16.7), the inverted gap-legend delays (ui_kits/desktop/kit.css:48–49; 10.19 uses them the right way round).
  - Push: PushDialog.jsx:218 drops the `--allow-*` flags; readme.md:217 and :219 claim behaviour jj v0.46.0 does not have (decision 16.25).
  - `--delay-drop-menu` 520 against the decided 260 (decision (a4) of 2026-10-14); ConfirmDialog's body does not name the evolog loss of `jj op abandon` (DS ConfirmDialog.prompt.md:4–5; 9.21); menu examples with bare commands (decisions 16.39, 16.44); the menu bar's Title Case (readme.md:200–207) against the sentence-case rule (readme.md:49; decision 16.42 (o) keeps Title Case for the menu bar only); the pressed scope pill in night yellow at 4.40:1 (left as is under decision 16.12); the Fetch card's ⇧⌘F (decision 16.42 (m)); "branch" in ProjectRow and ProjectMenu (11.5 says "bookmark"); ResizeEdge's "detach" and "splitter" (decisions 16.23, 16.24).
  - **Follow-up:** mention them with the next round, if Ralph wants the DS cleaned up.
- **⇧⌘J against the AtPill's "select it".** None; a record.
  - DS AtPill.prompt.md:9 says the pill scrolls to @ "and select[s] it". Decision 16.18 (V3 §5.5) keeps scroll only, for the pill, ⌘J and ⇧⌘J. The DS is not updated.
  - **Follow-up:** the next round.
- **The DS's "Still open" list.** Medium: no story covers these (DS readme.md:336).
  - A repository that will not load (not a jj repo, a broken `.jj`, no permission); an operation that fails half-way (which toast, what the op log shows); the About window (11.13 keeps the system's standard panel); whether a finished fetch may notify or badge the Dock.
  - **Follow-up:** design them in a later round; then stories.
- **The unused `pull` glyph.** None; a record.
  - The DS keeps `pull` among the glyphs "not used anywhere yet" (DS readme.md:346). jj has no pull; 11.10 removes the mock Pull button. The glyph is copied with the other 58 (decision 16.32) and stays unused.

### Declined or deferred by Ralph

- **A Workspaces section in the Project menu and a `<name>@` go-to.** None; declined by Ralph on 2026-10-15 (decision 16.27; round-2 prompt header item 4; V2 §6).
  - Workspaces stay visible in two places without a new surface: `name@` on cards (10.3, decision 16.28) and the workspace name in Undo Timeline rows (11.9 item 5).
- **Reads with `--ignore-working-copy`.** None; declined (CLI parity, decision 16.28).
  - While the working copy is stale only the no-snapshot reads work (`commit_contents`, `log_defaults`, `workspace_root`); the way out is 9.23's `update-stale`.
- **Patrol and Patrol MCP.** Low; deferred (decision 16.31).
  - **Follow-up — revisit trigger:** Patrol's `$.platform.macos` ships AND its binding works with a real windowing owner (several views). Until then Marionette 0.7.0 plus the CGWindowList probe cover it.

### Windows and the shell

- **Configurations floats over Settings and Projects too.** Low; watch (decision 16.42 (b), Claude's proposal; 11.12 item 6).
  - The `revset-configs` window takes `.floating` while Zanshin is active, so it also sits above Settings and Projects.
  - **Follow-up:** if that annoys in use, float it only above the project window, for example by lowering it while Settings or Projects is key (Claude's proposal).
- **Several workspaces of one repository in the project registry.** Low; open (r3out workstream.md critique 2, MISSED).
  - The registry (11.5) is keyed by path. With no Workspaces section (decision 16.27) a user can still add a sibling workspace's folder. Whether it is its own entry or a child of its repository is not decided.
  - **Follow-up:** Ralph decides when 11.5 is refined.

### Tooling: Widgetbook, Marionette, icons

- **Widgetbook's dev plugins reach the release build.** Low (11.11; decision 16.29).
  - Widgetbook's dev-only plugins (`url_launcher_macos`) end up in release builds (flutter#163874), and adding it changes the app's `GeneratedPluginRegistrant`. Catalogue builds also run the `zanshin_core` build hook.
  - **Follow-up:** open. Once 11.11 adds Widgetbook, check whether `url_launcher_macos` ships in the release bundle, and keep it out if it does (Claude's proposal; 11.11 does not cover it).
  - **2026-10-18, Story 11.11:** checked — it ships: Widgetbook adds `url_launcher_macos` to `app/macos/Flutter/GeneratedPluginRegistrant.swift` and the generated SwiftPM plugin package, which serve every build mode, so it links into a release `Zanshin.app` (flutter_tools filters dev plugins only on Android, Linux and Windows; flutter#163874) (commit ff1ccc6); left: Ralph decides how to keep it out — accept it until flutter#163874 lands (registered, never called), a pure-Dart stub override of `url_launcher_macos` in the workspace root, or the catalogue as its own app package (against 11.11's non-goal).
- **Marionette's limits.** Low (decision 16.31; r3out tooling.md).
  - Coordinate gestures still hit the first view; screenshots are "all views, in attach order", unlabeled and Flutter-layer only; bounds carry no view id. Hence the rule: match by Semantics identifier or text, never by coordinates, and scope listings with `ancestor_keys` on keyed window roots.
  - **Follow-up:** retire the marionette fork branch `fix/multi-view-gestures` once `marionette_flutter` ^0.7.0 is in (11.11 non-goal).
- **The IconRegistry needs a hot restart.** Low (decision 16.32).
  - The registry loads the precompiled icons once at boot, so a changed icon shows only after a hot restart.
  - **Follow-up:** measure the paint cost of `ZanshinIcon`'s saveLayer per icon on a large graph; batch or cache only if it shows in frame times (Claude's proposal).

### Platform and debt

- **Flutter on macOS still does not report Reduce motion.** Medium; still open (the 2026-10-14 entry "macOS never reports Reduce motion to Flutter" above).
  - Decision 16.4 makes reduce motion a per-property rule; it stays inert on macOS until 11.1 item 7 feeds `MediaQuery.disableAnimations` from `zanshin_shell`.
- **Selected glyphs in read-only text keep their colour.** Low; known debt (decision 16.10).
  - Text fields recolour selected glyphs through `buildTextSpan`. Read-only text (the diff, ids) paints only the highlight for now.
  - **Follow-up:** a later story, if the contrast is missed (DS readme.md:175–179 measures it).

## Surfaced in Story 11.1 (bmad-build-auto, 2026-10-17)

- **The Swift side of the extended ShellTheme has no automated test, and `cargo make test` never compiles it.** Medium.
  - `packages/zanshin_shell_macos/macos/zanshin_shell_macos/Package.swift:17` declares no test target and `Makefile.toml:47-75` (the `test` flow) runs no `flutter build`; only the Dart decoding in `packages/zanshin_shell_macos/lib/zanshin_shell_macos.dart` is tested.
  - **Follow-up:** a Swift test target or a runtime smoke check; until then `flutter build macos --debug` is the compile check.
- **The Multicolor check compares the reported aqua accent with #4757a1 exactly, so an off-by-one channel from 11.4's AccentColor asset would show the Blue family.** Medium (unverified).
  - `app/lib/src/shared/design/zs_appearance.dart:79` compares `shell.accentColor == ZsAccents.native`; the shell packs `controlAccentColor.usingColorSpace(.sRGB)` rounded to 8 bits (review pass 2026-10-17).
  - **Follow-up:** on a Mac with 11.4's colorset, check that Multicolor reports exactly 0xFF4757A1 (an sRGB colorset should); if not, compare per channel with a ±1 tolerance.
- **The live half of the reduce-motion, contrast and accent witnesses ("toggling updates the running app") is verified only against a fake shell.** Medium.
  - `app/test/features/app/zanshin_app_test.dart` and `packages/zanshin_shell_macos/test/zanshin_shell_macos_test.dart` drive the `RecordingShell` fake and a mocked MethodChannel; the new observers in `ZanshinShellPlugin.swift:47-66` and the splash feed in `app/lib/src/features/bootstrap/boot_window_host.dart` run only in the real app (no Swift test target; the host needs a live engine).
  - **Follow-up:** Ralph's manual check (toggle macOS Reduce motion, Increase contrast and the accent with the app running); later a Swift test target or a runtime smoke check.

## Surfaced in Story 11.2 (bmad-build-auto, 2026-10-17)

- **The cost of glass (design question (a)) is not measured: profile-mode frame times over a scrolling 10k graph with the six islands need 10.1's synthetic recording and 11.3's host.** Medium.
  - epics.md Story 11.2 Design status (a) and its witness "In profile mode, frame build and raster times over a scrolling 10k graph with six islands are recorded, not gated"; `sprint-status.yaml` lists `10-1-graph-viewport-2d-virtualized` and `11-3-floating-overlay-host` as backlog.
  - **Follow-up:** once 10.1 and 11.3 land, measure in profile mode with the three top-bar islands, the rail, the inspector and the minimap open, record the numbers in that story's notes; a missed frame budget goes to Ralph (solid while scrolling, or fewer blurred surfaces).
  - **2026-11-01, Ralph:** handed to Story 10.12 — it mounts all six islands in the project window, so its run measures (10.1 is done). Covered by Story 10.12.
  - **2026-11-02, console session (Ralph asked):** measured with five islands (no minimap yet) over a scrolling synthetic 10k graph, profile mode, M4 Pro at 60 Hz (commit 4d41b41e; `docs/perf/glass-profile-2026-11-02.md`, harness `app/integration_test/glass_profile.dart`, renamed `glass_profile_test.dart` in Story 12.1): glass raster avg 5.8 / p99 6.6 ms vs solid 2.5 / 3.4 ms, build ≤ 4.3 ms; 16.7 ms budget holds (1–3 frames of ~17 ms per 600, one 86 ms frame after the cold build). No decision needed; left: re-measure with the minimap (10.16) and at 120 Hz on the built-in display.
  - **2026-10-29, Ralph:** 10.1 and 11.3 are done, but the measurement waits until the inspector (10.8) and the minimap (10.16) exist, so all six islands are open. Covered by Stories 10.8 and 10.16.

## Surfaced 2026-10-17 while reviewing where 11.1 and 11.2 put their code (console session, Ralph)

_Ralph asked whether the design, theme and UI code that 11.1 and 11.2 put in `app/lib/src/shared/` should live in packages of their own. He decided yes: Story 11.14 moves the tokens, the materials and the DS icons into `packages/zanshin_ui` before 11.11, and 11.11 builds its controls there. It supersedes 11.1's design question (a) ("a package only once a second consumer outside the app appears"). Epics.md and sprint-status.yaml carry it; what follows is only what 11.14 leaves open._

- **`zanshin_ui` depends on `zanshin_settings` and `zanshin_shell`.** Low; not in 11.14's scope (its non-goal).
  - `zs_appearance.dart` reads `AccentSource` from the settings package and `ShellTheme` from the shell package, and `zs_root.dart` reads `ShellTheme`. So a change to either package reruns the UI package's gate steps, and the design layer knows the settings model.
  - **Follow-up:** if it ever hurts, the appearance scope takes plain values (an accent-source enum of its own, a theme snapshot), and the app maps the settings and the shell onto them.
- **Older paths in this file.** Info. The "Surfaced in Story 11.1" and "Surfaced in Story 11.2" sections cite `app/lib/src/shared/design/`, `materials/` and `widgets/`. After 11.14 those files are in `packages/zanshin_ui/lib/src/design/`, `materials/` and `icons/`; read the old paths that way. The sections stay as written.

## Surfaced in the closing run of Story 11.14 (bmad-build-auto, 2026-10-17)

- **The Shippori Mincho subset lost the name table's licence description and licence URL (name IDs 13 and 14), so the two shipped TTFs carry only their copyright line.** Low.
  - `packages/zanshin_ui/assets/fonts/Shippori_Mincho/ShipporiMincho-{Medium,SemiBold}.ttf` hold only name IDs 0–6 (pyftsubset's default `--name-IDs`; the command is in `SUBSET.txt`), while Inter and JetBrains Mono keep 13/14. The OFL text now ships in the bundle's NOTICES, so the licence still travels with the app; OFL-FAQ 2.4/2.8 ask a modified font to keep its licence metadata.
  - **Follow-up:** re-run the subset with `--name-IDs='*'` (or `0-6,13,14`) from the full fonts in git history and note it in `SUBSET.txt`.
- **The fonts' OFL entries in the NOTICES belong to no package, so a licence page (`LicensePage`, `showAboutDialog`) would not list them.** Low.
  - The three `OFL.txt` files use CRLF line endings; Flutter's runtime parser (`services/binding.dart` `_parseLicenses`) splits a chunk's package names off at the first `\n\n`, finds none and files each OFL text under no package. The texts are in `NOTICES.Z` (the OFL's containment condition holds); the app has no licence page yet, and before the closing run the texts were not in the NOTICES at all.
  - **Follow-up:** with the story that adds a licence page or About box: register the texts under their family names (an LF copy headed by the name, or `LicenseRegistry.addLicense`).

## Surfaced in Story 11.11 (bmad-build-auto, 2026-10-17)

- **On a real Mac a busy control shows the arrow, not a busy cursor: the macOS embedder maps `SystemMouseCursors.progress` to the arrow.** Low.
  - `engine/src/flutter/shell/platform/darwin/macos/framework/Source/FlutterMouseCursorPlugin.mm:34-61` maps no `progress` or `wait`; they fall back to the arrow. The Zs controls set `progress` while busy (DS readme.md:106, :129); widget tests see it, the screen does not.
  - **Follow-up:** accept it, or draw a busy cursor natively (a custom `NSCursor` through the runner) if Ralph wants the DS's `progress` on screen.
- **VoiceOver on macOS may not read what the Zs controls put in semantics hints and tooltips (the disabled reason), nor a checkbox's mixed state or menu roles.** Medium (unverified).
  - Read from the engine, not run: `accessibility_bridge.cc:313-362` derives the AX role from flags only (`SemanticsRole` is never copied, :591-645), uses the hint only for the ignored-node check (:381-384); `ax_platform_node_mac.mm:585-596` (AXHelp) never reads the stored tooltip, and AXValue reports mixed as 0 (:617-623). 11.11 follows the DS and puts the disabled reason in the hint (DS components/base.css:38).
  - **Follow-up:** check a disabled-with-reason button, a mixed checkbox and a menu with Accessibility Inspector; if confirmed, carry the reason in the label or value, or fix it upstream.
- **material_ui's `TextField` paints no selection while unfocused, so a Zs text field never shows the unemphasized selection of an unfocused field.** Low.
  - `material_ui-1.5.0/lib/src/text_field.dart:1740` passes the selection colour only while focused; DS readme.md:177 asks for the unemphasized grey in an unfocused field. Inside an inactive window the focused field does show it.
  - **Follow-up:** none until a screen needs a kept selection in an unfocused field; then paint it in the well (`getBoxesForSelection`) or wrap `EditableText`.
- **The rule "`marionette_mcp` must match `marionette_flutter` exactly" cannot be kept as written: the app allows `^0.7.0` and the documented install command takes the newest `marionette_mcp`.** Low. (Surfaced in the review.)
  - `marionette_mcp-0.7.0/lib/src/vm_service/vm_service_context.dart:110-125` refuses any other binding version; `app/pubspec.yaml:22` allows `^0.7.0` (the lockfile holds 0.7.0 until a `pub upgrade`), and `project-context.md:557-558` installs with a bare `dart pub global activate marionette_mcp`, so either side can move to 0.7.x alone and agents can no longer connect.
  - **Follow-up:** Ralph's call: pin `marionette_flutter` exactly, or document `dart pub global activate marionette_mcp <the lockfile's version>` and bump both together.

## Surfaced 2026-10-18 while comparing the Widgetbook catalogue with the DS cards (console session, Ralph)

_Ralph found four defects in the catalogue (Select chevron, a second scroll bar, the Skeleton loop, unlabelled Appearance fields; fixed in `088c577`). Claude then compared 17 of the 25 control families with the DS cards, rendered full size with headless Chrome, through Marionette (night, multicolor); the two control deviations and the catalogue gaps it found are fixed in `9c033ef` and `407df81`. Since then Claude checks every UI change that way (house rule "Tests", amendment 2026-10-18, `8b6b68d`). What follows is what the session left open._

- **Not yet compared with the DS: Link, Badge on its own, Kbd, Spinner, ProgressBar, Presence, and every family in paper, in an inactive window and under increased contrast.** Low.
  - The 2026-10-18 comparison covered the other 17 families in night with the multicolor accent only.
  - **Follow-up:** compare them the same way (Marionette `zanshinCatalogue.open` with `theme` / `inactive` / `contrast`, against the DS cards).
- **The field list's danger row is highlighted in the blue-grey `--fl-on`, while the DS menu's danger row highlights in red (`dangerHover`).** Low (unverified).
  - Seen in the catalogue's "Field list" state matrix; whether the field-attached list follows the menu's danger rule was not checked against the DS.
  - **Follow-up:** check the DS rule for a field-attached list's danger row; align `ZsFieldList` if it follows the menu.
- **The DS Skeleton sweep jumps at every loop, and Zanshin deliberately deviates.** None; a record.
  - DS components/controls/controls.css:62, :67 moves the band only from `background-position:150%` to `-50%`, so half of it stays on the bar at both ends; `zsSkeletonBand` (`packages/zanshin_ui/lib/src/controls/zs_skeleton.dart`) lets it enter and leave whole (`088c577`).
  - **Follow-up:** mention it with the next Claude Design round.
- **Golden tests: Ralph asked whether goldens could compare against the DS and serve as extra tests.** Open; no decision.
  - Claude's proposal: goldens of the catalogue's state matrices (night and paper, real fonts loaded) as regression tests, plus a generated side-by-side sheet (DS card through headless Chrome next to the golden) for review, not as a gate; a pixel-exact comparison with the browser cannot work. It needs a story, because the house rule "Tests" ("no golden tests") and 11.11's non-goal say otherwise.
  - **Follow-up:** Ralph decides whether to write the story (or a spike with one component first).

## Surfaced in Story 11.3 (bmad-build-auto, 2026-10-18)

- **The pinned panel's title takes the token `--type-panel-title` (15/600) while the desktop kit draws 13/600; a design question for the next DS round.** Low.
  - DS tokens/typography.css:29 against DS ui_kits/desktop/kit.css:84-86 and the export's 13 px h3 (app.css:1174-1179); both are DS tokens or CSS, the same tier of precedence. `app/lib/src/features/shell/pinned_panel.dart` uses the token.
  - **Follow-up:** ask in the next Claude Design round which size the panel header takes.
- **A rail button loses its hover fill while the pointer is inside its preview, where the kit keeps it (`.is-hov`).** Low.
  - DS ui_kits/desktop/kit.css:66; `ZsControlCore._syncHover` (`packages/zanshin_ui/lib/src/controls/zs_control_core.dart:252`) rewrites `WidgetState.hovered` from the pointer, so no external hovered state survives; the epics list only `--fl-hover` and `--fl-on` (epics.md:12107).
  - **Follow-up:** if Ralph wants the kit's look, the core gains a way to hold a hover the pointer did not make (or the rail paints the fill itself).

## Surfaced in the closing run of Story 11.3 (bmad-build-auto, 2026-10-18)

- **`ZanshinFfiModule`'s version wrapper never frees the Rust-allocated C string it reads, against `zanshin_ffi_version`'s caller-frees contract.** Low.
  - `packages/zanshin_core/lib/src/ffi/zanshin_version.dart:15` returns `bindings.zanshin_ffi_version().cast<Utf8>().toDartString`, a tear-off over a pointer never passed to `zanshin_string_free` (contract: `bindings.dart:792`, `crates/zanshin-ffi/src/lib.rs:65-72`, `docs/ffi-abi.md:28`). Pre-existing; since the closing run no production code calls it, only `app/test/native_asset_smoke_test.dart:12` and `packages/zanshin_core/test/ffi/zanshin_version_test.dart:26`.
  - **Follow-up:** copy the string and free the pointer in the wrapper, or retire `ZanshinFfiModule` in favour of `GetDiagnostics` (`diagnostics.dart:15-29` already carries `appVersion` and `gitSha` and frees its buffer); the raw-path test in `zanshin_version_test.dart:36-47` stays the extern fn's coverage witness either way.
- **Two DI bindings in `MainComponent`, `GetDiagnostics` and `IconRegistry`, are registered but consumed by nothing, so every build_runner run in `app/` prints two unused-binding warnings.** Low.
  - The regenerated `app/lib/main.inject.dart` builds `getDiagnostics$Provider` and `iconRegistry$Provider` and hands them to nothing (modules at `app/lib/main.dart:118-124`); the warnings were also in Story 11.3's build_runner output. Pre-existing.
  - **Follow-up:** the first story that consumes diagnostics or the registry through DI wires it; otherwise drop the unconsumed modules from the component, so a new unused-binding warning stands out.
  - **2026-10-18, closing run of Story 11.6:** `GetDiagnostics` now has a DI consumer, the Projects environment's `jjLibVersion()` (commit 23ddab3); left: `IconRegistry`.

## Surfaced in Story 11.4 (bmad-build-auto, 2026-10-18)

- **AppKit posts no notification when entering full screen fails, so the window chrome watch takes a full-screen entry that has not arrived after 2 s as failed.** Low.
  - The spec's trigger list (spec-11-4-window-chrome-floating-layout, Design Notes "Measurement") names `didFailToEnterFullScreen`; `NSWindow` has no such notification (only the delegate's `windowDidFailToEnterFullScreen(_:)`, and the engine owns the delegate), and `flutter build macos` failed on it. `WindowChromeHost.swift` clears its entering flag on `didEnterFullScreen` / `didExitFullScreen` and, failing both, after `enterFullScreenTimeout` (2 s, Claude's proposal).
  - **Follow-up:** Ralph's full-screen check (⌃⌘F in and out) covers the normal path; if a failed entry ever shows the bar at 12 for those 2 s, or the engine starts forwarding window-delegate calls, switch to the delegate.
- **The native half of Story 11.4 is verified only by `flutter build macos --debug`, one live block report and the asset test: the rings' colour and theme switch, full screen, the opaque rounded window, the 880 × 560 drag stop and Multicolor's native tint were not seen from this seat.** Medium.
  - No Swift test target exists (see the Story 11.1 entry above on `Package.swift`), and this seat has neither screen recording nor accessibility; the running app's log reported the block x 19–79, centre y 26, for view 2, and Marionette read the bar at 91 / 4–48 and the drag row at 0–60. This Mac runs the Orange accent, so the AccentColor exact-match item above stays unverified.
  - **Follow-up:** Ralph's manual checks as listed in spec-11-4-window-chrome-floating-layout § Verification; later a Swift test target or a runtime smoke check.

## Surfaced in Story 11.6 (bmad-build-auto, 2026-10-18)

- **Groups can be created, nested and moved, but not renamed or deleted: the DS gives group rows no ••• and no other surface.** Low.
  - DS `components/content/ProjectRow.jsx:42-51` (group row: chevron, folder, name, count only); epics.md:12442 (item 8 names only creating and nesting).
  - **Follow-up:** a DS round designs renaming and deleting a group (and what happens to its members); `ProjectRegistry` and the tree add them (`app/lib/src/features/projects/project_registry.dart`, `projects_tree.dart`).
- **Reordering rows has no keyboard path; the keyboard regroups only through ••• › Move to group.** Low.
  - epics.md:12428 (drag into groups and order); epic-11-context "a keyboard path" on every surface; no reorder key is designed (DS `ProjectRow.prompt.md:11` lists ↑ ↓ Home End → ← ↩ only).
  - **Follow-up:** a DS round names the keys (for example ⌥⌘↑ / ⌥⌘↓) and the tree maps them onto `ProjectRegistry.move` / `moveGroup` (`app/lib/src/features/projects/projects_tree.dart`).
- **The native folder picker and Reveal in Finder are unverified: only their Dart channel half is tested, and nobody has seen the NSOpenPanel sheet or the Finder selection.** Medium. (Surfaced in the review.)
  - `packages/zanshin_shell_macos/test/zanshin_shell_macos_test.dart` pins the method names and argument maps against a mocked channel; `ZanshinShellPlugin.swift` (`chooseDirectory`, `revealInFinder`) and `DirectoryPanel.swift` have no test harness (`app/macos/RunnerTests` is a stub); the run's visual check could not drive the panel (Marionette taps reach the catalogue's view only).
  - **Follow-up:** a manual check in the catalogue's Windows › Projects window: Add directory opens the panel as a sheet on that window with an "Add" button and adds the chosen folder; Clone's Choose… shows "Choose"; ••• › Reveal in Finder selects the folder in Finder (Ralph, or 11.12's run on its CGWindowList probe seat).

## Surfaced in the closing run of Story 11.6 (bmad-build-auto, 2026-10-18)

- **The jj-lib pin-bump steps do not name `zanshin_jj::JJ_LIB_VERSION`, the third place a bump must change.** Low.
  - `_bmad-output/project-context.md:190-192` (§ zanshin-jj "Pin bump (jj-lib)", step 1) names only `jj-lib` and `jj-cli`, and the root `Cargo.toml:40` `jj-lib` comment does not mention it; the guard `jj_lib_version_is_the_locked_jj_lib` (`crates/zanshin-jj/src/version.rs`) fails at step 3 with both values, so a bump meets it as a test failure.
  - **Follow-up:** add the constant to step 1 of project-context.md's pin-bump steps (and to the `jj-lib` comment in the root `Cargo.toml`).

## Surfaced in Story 11.12 (bmad-build-auto, 2026-10-18)

- **The window coordinator's native paths are witnessed only by Dart tests: the project window's red button, the Dock reopen, a launch that reopens a stored project (and one whose reopen fails), closing Projects to quit, and a theme switch restyling every native window.** Medium.
  - `app/test/features/window/app_window_coordinator_test.dart` and `app_windows_test.dart` drive the delegates and the `reopen` channel on flutter_test's windowing owner; the run's native check saw the launch with nothing stored (Projects as the only window), the catalogue's dialog windows and the floating level, but cannot press a traffic light or the Dock (no click injection on this seat) and opened no real repository (Ralph's registry is empty); no in-app theme switch exists before 11.7.
  - **Follow-up:** a manual pass on the running app: add a project in Projects (it closes, the project window opens), red button (Projects returns, the app keeps running), red button on Projects (quits), relaunch (the project window first), minimise and click the Dock (it comes back); and the theme switch once 11.7 has it.
- **A dialog window's first frame may show the Multicolor accent: every window root makes its own view model, which asks the shell for the theme asynchronously.** Low (unverified).
  - `ZanshinWindowRoot` builds a `ZanshinAppViewModel` per window through the DI's `ViewModelFactory`; until `ZanshinShell.getTheme` answers, `ZsAccentFamily.resolve` gives Multicolor (`packages/zanshin_ui/lib/src/design/zs_appearance.dart`). The engine shows a window on its first frame. The run's screenshots of opened windows showed the right accent, taken after the answer.
  - **Follow-up:** if a flash shows on a non-Multicolor Mac, seed a new root with the last report (one shared view model, or the last `ShellTheme` passed in) (Claude's proposal).

## Surfaced in the closing run of Story 11.12 (bmad-build-auto, 2026-10-19)

- **The remembered controllers' `create(plan)` glue — the plan's values into the `*MacOS` constructors, `runnerArguments` into the `restore` call, and `createRememberedWindow`'s dispatch — runs in no test; only a running app's DEBUG `zanshin.window` lines check it.** Low.
  - `planNativeWindow` is pinned (`app/test/features/window/app_windows_test.dart`, `app/test/features/bootstrap/boot_window_host_test.dart`), but `RememberedWindowController.create` and `RememberedDialogWindowController.create` (`app/lib/src/features/window/remembered_{,dialog_}window_controller.dart`) cast the owner to `WindowingOwnerMacOS` and call FFI, and every window test injects `FakeWindowFactory` (`app/test/helpers/fake_windows.dart:33-56`). The closing run's catalogue showed the project kind and Projects' spec with the right masks, `restorable false`, level 0.
  - **Follow-up:** an engine-backed macOS test (`app/integration_test`) that creates one window per kind and reads its style mask and level back, or the runtime smoke check; until then the DEBUG `zanshin.window` lines and the CGWindowList probe.

## Surfaced in Story 9.23 (bmad-build-auto, 2026-10-19)

- **The update-stale "concurrent tree" refusal has no end-to-end witness.** Low.
  - The check (`stale.rs::recover_at`, the CLI's `update_stale_working_copy`) needs the working-copy state to change between the recovery's stale snapshot and its second lock — a race no in-process test can stage deterministically (the stale snapshot rewrites the recorded tree first). Its mapping is pinned (`jj.concurrent_working_copy`, unit tests in `snapshot.rs` and `zanshin-ffi/src/workspace.rs`).
  - **Follow-up:** none planned.

## Surfaced in Story 9.15 (bmad-build-auto, 2026-10-19)

- **`squash` reports its abandonments in `MutationResult`.** Low.
  - The abandoned sources ride `abandoned_change_ids` (as `git_fetch` reports jj-lib's own abandonments there) and the replacement of an abandoned `@` rides `new_change_ids` (as for `abandon`); `split` names its one new change id there too. The field docs (Rust and Dart) say so.
  - **Follow-up:** none unless 10.9's toast needs another shape.
- **`split` without `-m` cleans both descriptions as a saved editor buffer would.** Low.
  - The CLI's `edit_multiple_descriptions` runs `cleanup_description_lines` over each block, so a description lacking its final newline gains one and `JJ:` lines in it are dropped; Zanshin applies the same cleanup (`split_builders`). Common descriptions are unchanged; the oracle's `split_paths_editor` matches the CLI, and `split_without_a_message_cleans_the_description_like_a_saved_buffer` (`crates/zanshin-jj/tests/squash_split.rs`) pins the cleanup.
  - **Follow-up:** none.

## Surfaced in Story 9.20 (bmad-build-auto, 2026-10-20)

- Cancelling a clone (and a push) is I9's remainder ("Surfaced in Story 11.6", "Clone shows no progress and cannot be cancelled …"): jj-lib 0.46.0 exposes no hook (`jj-lib-0.46.0/src/git_subprocess.rs:803-829`, `:885-909`).

## Surfaced in Story 9.52 (bmad-build-auto, 2026-10-20)

- **No Dart witness for a successful worker clone (the reserved handle id is registered and usable).** Medium.
  - Inside `dart test`, a helper-isolate clone still fails jj-lib's wait with "Failed to wait for the git process" (3 of 3 runs, re-checked in 9.52). `packages/zanshin_core/test/worker/network_operation_test.dart` accepts that outcome, so the `CreatedRepoHandle` branch of the `CloneRepoCommand` reply in `zanshin_worker.dart` never runs in Dart, and the Dart clone-cancel test may end at the pre-git checkpoint. The mid-git kill and clean-up are witnessed in Rust (`crates/zanshin-jj/tests/clone_cancel.rs`).
  - **Follow-up:** fix the child-reaping limit (deferred-work "No Dart real-cdylib witness for a SUCCESSFUL clone"), then add a Dart success-clone witness (`handleId` equals the announced id; `status()` works on it).
  - **2026-10-20, check:** the running app's clone works and its handle id is usable (the project window opened on it); only the `dart test` harness hits the reaping limit, so a Dart witness still needs that limit lifted.

## Surfaced in Story 9.24 (bmad-build-auto, 2026-10-21)

- **A tag whose target is not a commit (a tag of a tree or blob) is reported as "new upstream" on every poll.** Low.
  - The ref advertisement carries no object type and no objects are downloaded; jj imports only refs that peel to a commit (jj-lib 0.46.0 `git.rs:442-492`), so such a tag never reaches the view. `crates/zanshin-jj/src/remote_changes.rs` (tag diff).
  - **Follow-up:** none unless a user hits it; a fix needs the object type (an object download, or `git cat-file` after a fetch).
- **No Dart witness of a SUCCESSFUL remote-change poll: inside `dart test` the poll's `git ls-remote` wait fails with `jj.network_error: Failed to wait for the git process`, so Story 9.24's first acceptance criterion (moved `main` read from Dart) is witnessed in Rust only.** Medium.
  - The Dart VM's process manager reaps every child of its process while it has a child of its own running (in `dart test` the resident frontend-server), so `Child::wait()` on a git that exited on its own gets ECHILD — the limit "No Dart real-cdylib witness for a SUCCESSFUL clone" above records for fetch and clone. The poll spawns git exactly as jj-lib does (`create_command` / `wait_with_output`, as the spec asks), so it inherits it. `packages/zanshin_core/test/worker/remote_changes_test.dart` accepts that one outcome and checks the result whenever the wait wins (it lost in every local run); the moved/new/deleted diff is witnessed by `crates/zanshin-jj/tests/it/remote_changes.rs` and `crates/zanshin-ffi/tests/it/remote_changes_ffi.rs`, the Dart decoder by `test/ffi/remotes_test.dart`.
  - **Follow-up:** run `RepoHandle.remoteChanges('origin')` from the running app (where the clone's wait was verified to work, 2026-10-20) — or lift the reaping limit for the test harness (e.g. waiting on the child's exit through `kqueue` `NOTE_EXITSTATUS` instead of `waitpid`, which would diverge from jj-lib's wait) — Ralph's call.
  - **2026-10-21, Ralph:** Story 11.8 runs `remoteChanges('origin')` once in the running app (Marionette); epics.md 11.8 dated note. Covered by Story 11.8.

## Surfaced in Story 9.31 (bmad-build-auto, 2026-10-21)

- **The preview rows stop at the verbs' plan phase, so a template fault the verb hits after it still reads `Available`.** Low.
  - `describe` / `new` / `squash` / `split` render `templates.commit_trailers`, `templates.new_description` or `templates.draft_commit_description` after their plan fn (`mutate.rs::describe`, `new_change`; `squash_split.rs::squashed_description`, `describe_split`), and `duplicate` parses `templates.duplicate_description` after the location (`cmd_duplicate` @ v0.46.0), past `plan_duplicate` — a malformed template refuses the verb `jj.config_error` while its row said `Available` (the verb's refusal stays authoritative, as the story intends).
  - **Follow-up:** if the UI should grey those rows out, the template parse (not the render) can move into the plan fns.
  - **2026-10-21 (follow-on, spec-9-31-matrix-rows-rebase-b-revert-restore-absorb-interdiff):** the `Revert` row joins: `cmd_revert` parses `templates.revert_description` after the location, past `revert::plan_revert` (the spec keeps the parse in Story 9.18's transaction phase).
  - **2026-10-21, Ralph:** stays advisory — the verb's own refusal is authoritative (epics.md 10.10 dated note). Record.

## Surfaced in Story 9.56 (bmad-build-auto, 2026-10-21)

- **The CLI's generic, error-structure-derived hint families stay dropped on errors (revset parse/resolution "Did you mean …" and divergent-id hints, config "Check the config file: <path>", fileset, string-pattern and name-pattern parse hints).** Low.
  - CLI v0.46.0 `cli/src/command_error.rs` :892-989, :258-290, :831-874, `cli/src/revset_util.rs` :370-403, :512-520; Story 9.56 built `FfiError.hints` and filled the verb-specific hints only — these hang off the read-path error types (`RevsetError`, `ConfigError`, `FileError`, …).
  - **Follow-up:** a story that derives these hints from the jj-lib error structures and sets them through the existing `hints()` accessors.
  - **2026-11-16:** the config "Check the config file: <path>" family is done (closing run of Story 9.60, spec-9-60-closing-check-the-config-file-hint, commit e1f7295c).

## Surfaced in the closing run of Story 9.56 (bmad-build-auto, 2026-10-21)

Spec: spec-9-56-closing-commit-summary-template-hints.

- **The CLI parses `templates.commit_summary`, `templates.op_summary` and the short change-id template at the start of EVERY workspace command, so a broken one refuses every command and their parse diagnostics warn on every command; Zanshin parses the summary template only when a hint renders it (diagnostics dropped) and `templates.op_summary` never.** Low.
  - CLI v0.46.0 `cli/src/cli_util.rs:1272-1290` (`WorkspaceCommandHelper::new`: `get_string` of both keys, then `parse_operation_template` / `parse_commit_template` ×2 "to report error before starting mutable operation"); `crates/zanshin-jj/src/snapshot.rs` `CommandEnv::load` parses neither. Found while porting the summary hint.
  - **Follow-up:** parse the three templates in `CommandEnv::load` (the operation template needs an operation template language port), refusing `jj.config_error` and recording their diagnostics once per call.

## Surfaced in the console session after the 9.57 story loop (2026-10-22)

Residual risks Story 9.57's run named in its report but did not defer; Ralph decided each on 2026-10-22.

- **The rebase and lock error arms of `import_head_into_destination` are reached by no test.** Low.
  - `crates/zanshin-jj/src/convert.rs` `import_head_into_destination` (`rebase_descendants_with_options(..).map_err(convert_failed)?`, `lock_git_import_export(..).map_err(convert_failed)?`); the `.jj/` holding the lock is created in the same call, and a rebase fails only on a broken backend.
  - **Follow-up:** none — record. Ralph 2026-10-22: pure `?` forwarding of jj-lib errors, no test-only seam; Story 9.58 lists it as a non-goal.

## Surfaced in the follow-up review of Story 9.16 (bmad-build-auto, 2026-10-23)

- **No Dart round trip observes `keepDivergent`, so dropping the flag anywhere along `RepoHandle.rebase` → worker → `zanshinRebase` would still pass the zanshin_core suite.** Low.
  - `packages/zanshin_core/test/worker/rebase_test.dart` `every_rebase_field_crosses_the_buffer` passes `keepDivergent: true` on a history with no divergent commit; a divergent commit needs jj-lib directly (`crates/zanshin-jj/tests/it/rebase.rs` `divergent_b`), which the Dart API cannot do. The Rust side is covered (`the_rebase_reader_carries_every_flag`, `a_divergent_twin_already_in_the_destination_is_abandoned_unless_kept`); `simplifyParents` got its Dart witness in this pass.
  - **Follow-up:** a Dart round trip once the Dart API can produce a divergent change (e.g. an op-restore/concurrent-op verb), or none.

## Surfaced in Story 9.21 (bmad-build-auto, 2026-10-23)

- **`op diff --op @` of a merge operation whose parents both rewrote the same commits fails with jj-lib's internal error "Predecessors cycle detected around commit …", in the pinned CLI and in Zanshin alike.** Low.
  - jj-lib 0.46.0 `evolution::accumulate_predecessors` on the merged from-repo (`crates/zanshin-jj/src/op_diff.rs` `commits_diff`); pinned by `crates/zanshin-jj/tests/it/op_show_diff.rs` `op_diff_of_a_rebasing_merge_operation_fails_like_the_cli` (→ `jj.jj_lib_error`). The GUI's "Show changes" on such an op gets an internal error.
  - **Follow-up:** none in Zanshin (CLI parity); an upstream jj report if it matters to the Undo Timeline (11.9).

## Surfaced in Story 9.11 (bmad-build-auto, 2026-10-24)

- Nothing deferred: the spec's `deferred:` list is empty. All 24 parity-oracle scenarios (set, forget, track, untrack, their refusals) match the pinned CLI without a ledger entry.

## Surfaced in Story 9.13 (bmad-build-auto, 2026-10-24)

- Nothing deferred: the spec's `deferred:` list is empty. All 23 parity-oracle scenarios (file chmod, workspace forget / rename / remove and their refusals) match the pinned CLI without a ledger entry. I1 (a missing `@` as `jj.jj_lib_error`) is settled above in its own entry (already fixed by commit 3ee3f29, witnessed through `workspace_forget`).

## Surfaced in the staleness run (bmad-build-auto, 2026-10-25)

- **`diffedit`'s `right` comes from a separate `show` read, so a GUI that reads `show` after `select_tree` can pick up an autosave the selection never saw.** Low.
  - `select_tree` does not return the target's tree it selected in (`crates/zanshin-jj/src/select_tree.rs`, `SelectedTreeId`); the decided source is `ShowEntry.tree_ids` (`crates/zanshin-jj/src/diffedit.rs`, `DiffeditOptions.right`). The natural flow (diff from one `show`, `left` and `right` from that same `show`) is safe; only a `show` re-read between `select_tree` and `diffedit` reopens the loss.
  - **Follow-up:** the UI story that calls `diffedit` takes `left` and `right` from the one `show` it diffed; optionally `select_tree` could also return the target's tree ids (new surface, Ralph's call), or leave it.
  - **2026-10-25, console session:** the UI rule is in epics.md Story 9.17's staleness note; the optional `select_tree` return stays Ralph's call.

## Surfaced 2026-10-26 while updating dependencies after the story loop 9.25–9.46 (console session, Ralph)

- **notify is held at 8.2.0: with 8.2.1 the release `libzanshin_ffi.dylib` fails `dlopen` ("mis-aligned LINKEDIT string pool"); debug builds load.** Low.
  - notify 8.2.1 swaps its macOS backend (`fsevent-sys` → `objc2-core-services`). Bisected on the full update: that one change flips the release dylib from loading to failing, re-checked on a non-full disk (commit 28e0b40). `deny.toml` bans `notify@>=8.2.1`; `app/test/native_asset_smoke_test.dart` is the check. The linker-level mechanism was not investigated.
  - **Follow-up:** at the next dependency update (or jj pin bump), try the newest notify: if the release dylib loads, lift the ban in `deny.toml` and drop the pin.

## Surfaced 2026-10-26 while validating the design download `8468b99` (DS #10–#13) and folding it into Epics 10 and 11 (console session, Ralph)

- **11-13 was missing from `development_status`.** 653bac20 ("trim done stories") dropped `11-13-menu-bar-shortcuts: backlog`, though 11.13 is open (Stufe 5). Restored with its old text plus the Revert note. The same commit set 9-43 and 10-18 to `declined` (Ralph confirmed 9.43 on 2026-10-26); their yaml comments and epics.md headings now say so. Low.
- **DS line citations in `zs_colors.dart` drift.** The download inserts three lines into `tokens/colors.css` at :31 and one at :88, so the doc comments citing colors.css past :30 point three or four lines off. The house rule keeps older citations unrewritten; only the new `hatch` / `hatchMark` comments cite this download. Low.
- **The hatch under increased contrast** stays a 1.20 : 1 texture; the DS lists it as open (DS readme.md:339) and carries the state in the word. Nothing to build until the DS decides. Low.

## Surfaced in Story 10.1 (bmad-build-auto, 2026-10-26)

- **`KeepAlive(keepAlive: pinned)` is inert: pinned cards are laid out on every pass instead of resting in the keep-alive bucket.** Low.
  - Flutter's 2D element loses a kept-alive off-screen child when a reload moves its vicinity ("Expected to re-use an element"), so `_layoutNode` clears `parentData.keepAlive` after layout (`app/lib/src/features/graph/graph_viewport_render.dart`, the WHY comment in `_layoutNode`). Pinning still holds through the node key, and the pinning witness (o) passes.
  - **Follow-up:** none unless pinned-card counts grow large. Otherwise revisit when Flutter fixes keep-alive across vicinity moves, or when 10.15 or 10.10 pins many cards.

## Surfaced in the follow-up review of Story 5.1 (bmad-build-auto, 2026-10-27)

- **The repo ships Apache-2.0 code without the Apache-2.0 licence text, and its manifests still say `license = "MIT"`.** Medium.
  - `crates/zanshin-jj/src/source_symbol.rs:1` is a verbatim port of jj's `cli/src/source_symbol.rs` (SPDX `MIT AND Apache-2.0`, jj's copyright in the module doc), but the root has only an MIT `LICENSE` and `Cargo.toml:19` sets `license = "MIT"` for every crate (`zanshin-jj` inherits it). Apache-2.0 §4(a) asks for a copy of the licence with redistributions; the linked Apache-2.0 dependencies (jj-lib, jj-cli) already raise the same question for any shipped binary.
  - **Follow-up:** Ralph decides the project's licence notices: e.g. add `LICENSES/Apache-2.0.txt` (or `LICENSE-APACHE`) plus a third-party NOTICE for the app bundle, and set `zanshin-jj`'s `license` to `MIT AND Apache-2.0`.
  - **2026-10-29, Ralph:** Apache text + NOTICE. Done (console session): `LICENSE-APACHE` (jj's `LICENSE` @ v0.46.0, verbatim) at the root, `zanshin-jj`'s `license = "MIT AND Apache-2.0"`, `source_symbol.rs` points to the copy (jj ships no NOTICE file, so §4(d) does not apply); left: a third-party notice for the Rust crates in the app bundle, with the release-phase `[licenses]` table in `deny.toml`.

## Surfaced 2026-10-31 in the console review of Stories 10.2–10.5 (Marionette, Ralph)

_Claude checked the day axis, the cards, the edges, the view model and the stale notice in the running catalogue against the DS cards, demonstrated D11 and the midnight case with temporary hand layouts (not committed), and measured paint times; Ralph decided the open questions of the story loop 10.2–5.5. The fixes are spec-fix-10-2-10-5-review (commit 20b5b0d)._

- **Graph paint times at 50k and 100k nodes, measured.** None; a record.
  - Profile build, synthetic layouts of the Scale case, 420 frames of wheel scrolling each (300 vertical at 60 px, 120 horizontal at 40 px), `FrameTiming` totals: 50k compact mean 3.1 / p99 5.3 / max 5.9 ms; 50k free 2.6 / 4.3 / 7.0; 100k compact 2.4 / 4.5 / 7.0; 100k free 2.6 / 4.8 / 6.7; no frame over 8.3 ms. Paint only: the real engine's layout time on large repos is 10.12's measurement. A covered window gets no vsync on macOS, so a profiling run needs the window in front.
  - **Follow-up:** none.
- **The change id stays jj's: prefix and rest without a gap, shortest(8) on detailed cards and shortest(5) on @ and compact cards; the DS draws "ov knl" (4 px gap, 5 characters).** Low; a decision (Ralph, 2026-10-31).
  - DS `components/graph/ChangeId.jsx` and `graph.css:34` (`gap:4px`, `length = 5`) vs spec-10-3-commit-cards.md:55-59.
  - **Follow-up:** the next design-artifacts round notes it in the DS (ChangeId).
- **Widgetbook 3.25 rebuilds a use case's whole subtree on every knob change (`workbench.dart:82`, `ValueKey(state.uri)`), so a use case's `State` does not survive a knob.** Low; a record for catalogue authors.
  - Found when `graph/viewport/view-model` never showed the stale notice over the last layout; fixed there by a key per Widgetbook instance (commit 20b5b0d).
  - **Follow-up:** none; a use case that must keep state across knobs holds it outside the keyed subtree.

## Surfaced in the follow-up review of Story 10.17 (bmad-build-auto, 2026-10-31)

- **The stack card, its offset layers, hatch, member list and bracket have not been compared against the DS cards in the running catalogue; only widget tests check them.** Medium (unverified).
  - The story's verification notes record "Not done: the Widgetbook/Marionette visual check against the DS cards"; the DS measurements (graph.css:27-29, the menu material, the 7 px bracket, the 20 px button) are checked only as rects, texts and semantics in `app/test/features/graph/graph_stacks_test.dart`.
  - **Follow-up:** run the Marionette / Playwright check of the `graph` catalogue's stack states against the DS cards and fix what differs.
  - **2026-11-01, console session (Marionette):** the collapsed stack card in `graph/floating-shell/controls` (night) matches graph.card.html and the UI kit — count badge, newest subject, id range, authors, date range (StackCard.prompt.md), offset layers; nothing to fix. Left: the hover member list, the bracket and its collapse button (hover-only; Marionette cannot hover — needs an "open" use case or a look by Ralph).

## Surfaced in Story 10.21 (bmad-build-auto, 2026-11-01)

- **The field is no true combobox with a listbox and an active descendant (item 9); VoiceOver gets the keyboard row only as the field's hint, unheard on a device.** Low.
  - Flutter's `SemanticsRole.comboBox` is unimplemented in this SDK (`flutter/lib/src/semantics/semantics.dart:198`); `graph_search_field.dart` sets `textField: true` plus the keyboard row's label as hint.
  - **Follow-up:** listen with VoiceOver; adopt the combobox/listbox roles once Flutter implements them.
  - **2026-11-01, Ralph (console session):** wait — no rework while Flutter lacks the role; listen with VoiceOver at the next Flutter bump and adopt the roles then.

## Surfaced in Story 10.23 (bmad-build-auto, 2026-11-01)

- **The toast's look, motion and the backdrop blur during its fade (I1) are unchecked in the running catalogue against the DS Toast card; only widget tests check them.** Medium.
  - Unattended run: no Marionette / Playwright check; `app/test/features/shell/shell_toast_test.dart` asserts `ZsFade` under the motion and no `Opacity`/`FadeTransition` above the glass, not the rendered blur (`app/lib/src/features/shell/shell_toast.dart`).
  - **Follow-up:** run the catalogue's Graph › Toast › Tones use case and compare it with `design_system/components/overlays/Toast.*` mid-fade.
  - **2026-11-01, console session (Marionette):** the four tones at rest match feedback.card.html's toasts (pill, tone icons, Undo/Retry chip, ×); nothing to fix. Left: the backdrop blur mid-fade — a still screenshot cannot catch it; a look by Ralph during Replay.

## Surfaced in the console-session fix run (bmad-build-auto, 2026-11-01)

- **A Project menu Recent row whose path is now a Git repository, a plain folder or inside a repository, or whose open is refused, still shows nothing.** Low.
  - `HomePage._openRecent` (`app/lib/src/features/home/home_page.dart`) hands only `ProjectOpenFailed` and `ProjectNotARepo(pathNotFound)` to `ProjectSession.failedOpen` (the decided "on a failure" plus the missing folder); the Projects window offers convert / init for the others. A registered jj entry turns into one only when its `.jj` is removed outside Zanshin (spec-fix-story-loop-leftovers-2026-11-01).
  - **Follow-up:** Ralph decides whether those outcomes also show Projects (its `_handle` would then open the convert / init offer), or stay silent.

## Surfaced in Story 11.13 (bmad-build-auto, 2026-11-01)

- **The Window menu may not list the open windows.** Low (unverified in the running app).
  - The engine builds a fresh `NSMenu` for `NSApp.mainMenu` and never sets `NSApp.windowsMenu`, so AppKit has no menu to add the window list to.
  - **Follow-up:** check the running app; if the list is missing, set `NSApp.windowsMenu` to the Window submenu from the runner after each `Menu.setMenus`.
  - **2026-11-02, Story 11.17 (commit b131abd3):** partly done — the runner sets `NSApp.windowsMenu` to the Window submenu after each menu build; the check in the running app is still open.

## Surfaced in Story 11.9 (bmad-build-auto, 2026-11-01)

- **A log of exactly a multiple of 50 operations costs one extra read at the end.** Low.
  - The bridge's `opLog` has no count or offset, so a full page cannot tell it was the last: `UndoTimelineModel.loadMore` asks for 50 more once and finds none (witnessed in `undo_timeline_view_test.dart`, 1,000 ops → limits 50 … 1050).
  - **Follow-up:** none until a cheap count exists (design question (b) waits on the same).
- **A disabled timeline action reads "Another action is running" also while the runner reports a stale working copy.** Low.
  - `UndoTimelineActions` exposes `actionsEnabled` only; a stale working copy normally shows the panel's "Working copy is stale" first, since `opLog` refuses it too.
  - **Follow-up:** none unless the two disagree in the running app.
- **The Undo Timeline use cases are not yet checked visually in the catalogue against the DS Callout "Undo Timeline" card and the kit's panel.** Medium.
  - Widget tests cover structure, colours and opacity only; the Marionette check (`zanshinCatalogue.open` on `undo-timeline/undo-timeline/*`) is pending.
  - **Follow-up:** run it, record the result in the spec's verification notes.

## Surfaced in Story 10.12 (bmad-build-auto, 2026-11-01)

- **No test drives `RepoGraphSource.layout` into a `LayoutContractException`, so its conversion to the `ffi.unknown` caption is checked only as a function.** Low.
  - `layoutContractFailure` is unit-tested (`app/test/features/graph/repo_graph_source_test.dart`); the `on LayoutContractException` at the call site (`app/lib/src/features/graph/graph_ports.dart`, `RepoGraphSource.layout`) needs a `RepoHandle` that throws, and a healthy backend never does.
  - **Follow-up:** a fake-handle seam in a later story that needs one anyway; none otherwise.
- **The Reload island and the peek's description, commit id and loading bar are not yet checked in the catalogue against the DS (`PeekCard`, the bar's ACTION group).** Low.
  - Widget tests cover structure and text only (`graph_peek_test.dart`, `home_page_test.dart`); the Marionette check of "Floating shell / Controls" and a hovered card's peek did not run in the unattended loop.
  - **Follow-up:** run it, record the result in spec-10-12-adopt-backend-layout.md's verification notes.

## Surfaced in Story 10.14 (bmad-build-auto, 2026-11-01)

- **The Bookmarks preview and panel are not yet checked visually in the catalogue against the DS rows.** Low.
  - Widget tests cover structure, text, opacity and colours only; the Marionette check of `bookmarks/bookmarks/{preview,panel,empty,stale}` (`app/widgetbook/folders/bookmarks.dart`) did not run in the unattended loop.
  - **Follow-up:** run it, record the result in spec-10-14-bookmark-list-panel.md's verification notes.

## Surfaced in Story 10.15 (bmad-build-auto, 2026-11-01)

- **The thin bookmark popover opens on a click (and VoiceOver's action), not on hover and keyboard focus as the 2026-09-28 note asks.** Low.
  - It is a `ZsMenuAnchor` menu, which takes focus, so a hover must not open it (`app/lib/src/features/graph/graph_card_menu.dart` `GraphBookmarkMenuHost`; trigger in `graph_card_render.dart` `_onTapUp` `_Area.bookmarks`).
  - **Follow-up:** the popover's later redesign gives it a non-focus-taking hover surface (10.6's hover-callout controller) and moves the trigger there.
- **The card menu, the bookmark popover and the name sheet are not yet checked visually in the running catalogue against the DS Menu card.** Low.
  - Widget tests cover rows, commands, enablement and closing only; the unattended run could not keep a `flutter run` alive for Marionette.
  - **Follow-up:** run the Marionette check of a card's ••• / right-click menu and the popover, record it in spec-10-15-card-action-menu.md's verification notes.

## Surfaced in Story 10.20 (bmad-build-auto, 2026-11-01)

- **The graph animations were not checked in the running app or the Widgetbook catalogue.** Low.
  - Unattended run: the timings are witnessed by widget tests only (`app/test/features/graph/graph_transition_test.dart`); Graph / Viewport / Operation (`app/widgetbook/folders/graph.dart`) was not looked at.
  - **Follow-up:** a Marionette check of Graph / Viewport / Operation (TimeDilation ×5) and of a real `jj new` / abandon / undo in the app.

## Surfaced in Story 10.22 (bmad-build-auto, 2026-11-01)

- **The jj log Configurations window has not been compared against the DS RevsetDialog cards in the running catalogue; only widget tests check it.** Medium.
  - Unattended run: no Marionette / Playwright check; Windows › Configurations window (`app/widgetbook/folders/windows.dart`) has no project, so it shows no count and `mine()` without an email (`app/lib/src/features/graph/revset_configs/revset_configs_window.dart`).
  - **Follow-up:** a Marionette check of the window in the running app (with a project) against DS components/search/RevsetDialog.

## Surfaced in Story 10.24 (bmad-build-auto, 2026-11-01)

- **The inspector's diff block lays out every line of the focused file eagerly; a multi-thousand-line file may jank.** Medium (unverified).
  - `app/lib/src/features/graph/inspector_diff.dart` builds a non-lazy `Column` under `IntrinsicWidth` (Unified) and an `IntrinsicHeight` per row (Side by side).
  - **Follow-up:** profile a large generated file in the running app; if it janks, build the hunks lazily or cap them with a "show more".
- **The inspector's diff view has not been compared against the DS DiffView / DiffHunk / FileRow cards in the running catalogue; only widget tests check it.** Low.
  - Unattended run: no Marionette / Playwright check (`app/widgetbook/folders/graph.dart` demo details carry a diff).
  - **Follow-up:** a Marionette check of the inspector's Changes and diff block against DS components/content.

## Surfaced in Story 10.25 (bmad-build-auto, 2026-11-01)

- **The commit/split composer, its checkboxes and the squash form have not been compared against the DS inspector in the running catalogue; the Widgetbook has no composer use case of its own.** Low.
  - Unattended run: no Marionette / Playwright check; only widget tests check the look (`app/lib/src/features/graph/graph_inspector.dart` `_Composer`; `app/widgetbook/folders/graph.dart` shows it only through the inspector demo).
  - **Follow-up:** a Marionette check of the composer (@ commit, split, the all-selected hint, the warn line) and the squash form against DS `ui_kits/desktop/inspector.jsx` / `kit.css:128-144`.

## Surfaced in Story 10.28 (bmad-build-auto, 2026-11-02)

- **The raw revset rule row and its two-line jj error have not been compared against the DS RevsetDialog cards in the running catalogue.** Low.
  - Unattended run: no Marionette / Playwright check; only widget tests (`app/lib/src/features/graph/revset_configs/revset_configs_window.dart` `_rule`). The catalogue's "My stack, no conflicts" configuration shows raw rows, but no raw-row error state.
  - **Follow-up:** a Marionette check of a raw row (no mode, no `Aa`, placeholder) and its error + "Did you mean" lines against DS `components/search/RevsetDialog`.

## Surfaced in Story 10.29 (bmad-build-auto, 2026-11-02)

- **A large operation may render slowly in the operation view.** Medium (unverified).
  - Non-lazy `ListView` rebuilt on every notify; the summaries' one `show` read also computes `fileChanges` for every referenced commit (`operation_changes.dart` `_readSummaries`, `OperationChangesView.build`).
  - **Follow-up:** time Show changes on a large rebase; if slow, a lazy list and a summary read without file changes.
- **The operation view has not been compared in the running catalogue (no DS card exists for it).** Low.
  - Unattended run: widget tests only; Widgetbook use case "Show changes" (`app/widgetbook/folders/undo_timeline.dart`) is ready for it.
  - **Follow-up:** a Marionette check of the Show changes use case (header, sections, files, Unified / Side by side).

## Surfaced in the closing run of Story 10.29 (bmad-build-auto, 2026-11-02)

- **`RepoHandle.interdiff` (the paths view behind evolog `-p` / `jj interdiff`) carries no `JJ-COMMIT-DESCRIPTION` block.** Low.
  - The CLI prints it through `show_inter_diff` for both (`cli/src/diff_util.rs` @ v0.46.0); `InterdiffView` (Story 9.6, `packages/zanshin_core/lib/src/worker/repo_handle.dart` `RepoHandle.interdiff`) returns paths only. `RepoHandle.diff(interdiff: true)` has it since this run.
  - **Follow-up:** a description field on the interdiff view (or callers moving to `diff(interdiff: true)`).

## Surfaced in the follow-up review of Story 10.30 (bmad-build-auto, 2026-11-02)

- **`epic-10-context.md` still lists Story 10.30 as backlog, and its "show jj's own error text in place" rule contradicts the new one-sentence rule beside it.** Low.
  - `_bmad-output/implementation-artifacts/epic-10-context.md:41` "(backlog)"; `:51` vs `:52` not reconciled.
  - **Follow-up:** reconcile at the next epic-context recompile (the one-sentence rule wins).

## Surfaced in Story 11.7 (bmad-build-auto, 2026-11-02)

- **The Settings window's running-app checks were not made: the Marionette comparison with the DS settings cards and the on-screen window behaviour (top edge kept, normal level, Esc does nothing, ⌘W and the red button).** Low.
  - The unattended run allowed only synchronous commands, so the catalogue was not launched; every witness runs over fake windows in `flutter test`.
  - **Follow-up:** open Windows › Settings window in the catalogue via Marionette and compare with `design_system/components/settings/settings.card.html` and `immutable-page.card.html`.

## Surfaced in Story 11.8 (bmad-build-auto, 2026-11-03)

- **The poll's real `remoteChanges('origin')` has not been run in the running app, and the Sync island and Push sheet have not been compared with the DS cards there.** Medium.
  - Ralph's 2026-10-21 note asks for one live run because `dart test` reaps the poll's git child; every sync test uses `FakeRemoteSync` (`app/test/helpers/fake_remote_sync.dart`); the unattended run launched no app.
  - **Follow-up:** in the running app (Marionette), move a bookmark on a project's `origin`, wait for or trigger the poll and check the badge reads it as `moved`; open the catalogue's Sync folder and compare with `design_system/components/push/push.card.html` and the chrome card's ACTION island.

## Surfaced in the follow-up review of Story 11.8 (bmad-build-auto, 2026-11-03)

- **The real-worker clone-with-ticket test passes whether or not `WorkerProjectRepos.clone` attaches the ticket, so clone Cancel and progress are unproven against the real worker.** Medium.
  - `app/test/features/projects/worker_project_repos_test.dart` accepts a finished clone or `jj.cancelled`; its only unconditional check (`ticket.cancelled`) is set by `CloneTicket.cancel` itself; other clone Cancel/progress tests use `FakeProjectRepos`, which attaches the ticket itself.
  - **Follow-up:** check it in the running app (clone a large remote, press Cancel, see the progress bar move and the clone end silently), or a deterministic real-worker witness if one becomes possible (`dart test` reaps jj-lib's git child).

## Surfaced in the bookmark-drop fix run (bmad-build-auto, 2026-11-03)

- **The new drop behaviour (bookmark release runs at once, change release only with the menu open) and the backwards-warning ghost were not checked in the running app; the ~80-character warning (shortened in commit 12a379b8) may wrap to several lines in the 340 px words box.** Medium.
  - Unattended run, widget/controller tests only (`app/test/features/graph/graph_drag_test.dart`); ghost words in `app/lib/src/features/graph/graph_view.dart` (`_GraphDragGhostLayer`), warning line in `packages/zanshin_ui/lib/src/controls/zs_drag_ghost.dart`.
  - **Follow-up:** a Marionette check of a forward and a backwards bookmark drag and a change drag (release before/after the menu); shorten the arb text `dragBackwardsWarning` if it wraps badly.
  - **2026-11-03, console session:** the ghost was checked in the catalogue (Materials › Drag ghost › Kinds, commit 6cf017db): the warning takes two lines under the command in `--warn`, fine; left: trying the new release rules live (Marionette cannot hold a drag), for Ralph in the running app.

## Surfaced in the drag leftovers run (bmad-build-auto, 2026-11-03)

- **The backwards-bookmark announcement is checked only at the Flutter accessibility channel; nobody has heard it with VoiceOver on a Mac, nor judged whether the ~80-character sentence on every backwards target is too chatty.** Medium.
  - `app/lib/src/features/graph/graph_canvas.dart` `_announceBackwards` (`SemanticsService.sendAnnouncement`); witness `app/test/features/graph/graph_drag_test.dart` (mocked `SystemChannels.accessibility`).
  - **Follow-up:** a VoiceOver pass dragging a bookmark backwards over two targets and back; shorten or drop the announcement if it is chatty.

## Surfaced 2026-11-03 in Ralph's VoiceOver try of the drag warning (console session)

- **VoiceOver read the backwards-bookmark announcement with an American voice over what sounded like German text.** Low.
  - Ralph, 2026-11-03: "eine Amerikanerin, die deutschen Text vorgelesen hat". The app ships English strings only (`app/lib/l10n/app_en.arb`); `SemanticsService.sendAnnouncement` in `app/lib/src/features/graph/graph_canvas.dart` (`_announceBackwards`) passes no language, so macOS may pick the voice from one locale and the text's language from another (app locale vs. system language German).
  - **Follow-up:** look at it together on the Mac — which text was spoken, the app's locale and `CFBundleDevelopmentRegion`/`CFBundleLocalizations` in `app/macos/Runner/Info.plist`, and whether the announcement needs an explicit locale. Not urgent (Ralph).

## Surfaced 2026-11-04 in the jj 0.46.0 → 0.47.0 pin bump (console session)

_The bump ported every CLI change that needs no API change (root-merge refusal removed, `reset_head` staging area, push export/`some_pushed`, fetch expansion per remote, fetch description `", "`, `workspace add` order/attribution, capped "Did you mean" hints, builtin diff-editor tree merge, push validator counts remote tags, `workspace remove` / snapshot-config order / `export git refs` / sign-on-push op). These need a public API / FFI decision._

- **`zanshin_git_remote_changes` no longer refuses a filter that cannot become a refspec.** Low.
  - jj-lib 0.47 made `expand_fetch_refspecs` private (only `GitFetch::fetch` expands); the poll now just matches, the next fetch refuses. Porting the ~80-line private expansion check was not worth it for a non-CLI poll.
  - **Proposal:** leave it.
  - **Follow-up:** none — Ralph, 2026-11-04: leave it. Record.
- **`resolve`'s "too many sides" hint changed and `:editor` resolves any number of sides (0.47).** Low.
  - `merge_tools/mod.rs`, `command_error.rs:625-629` @ v0.47.0; Zanshin's `ConflictNotResolvable` carries no hint (predates 0.47).
  - **Proposal:** decide with the resolve UI whether `ResolveTool::Files` should lift the two-sides limit like `:editor`.
- **Rust 1.99 lint `assert_is_empty` allowed workspace-wide** (`Cargo.toml` `[workspace.lints.clippy]`) — its fix for ~270 test asserts is `assert_eq!(x, [] as [T; 0])`. Revert if preferred.
- **`spikes/graph-layout-ab/rust-inputs` not rebuilt** (own `Cargo.lock`, path deps on zanshin-jj, still `chrono`); outside the gate.

## Surfaced in Story 11.22 (bmad-build-auto, 2026-11-04)

- **A new remote tag refused as "Refusing to create new remote tag X@R" gets no fix-it, though jj's hint names `jj tag track X@R`.** Low.
  - Zanshin has no `jj tag track` verb (only `RepoHandle.bookmarkTrack`); `_fixIt` in `app/lib/src/features/sync/push_sheet.dart` offers Track for bookmarks only.
  - **Follow-up:** a tag track/untrack verb (CLI `jj tag track` @ v0.47.0) through FFI, then a Track chip for tag rows.

## Surfaced in Story 10.31 (bmad-build-auto, 2026-11-06)

- **The Marionette witness on `dart-intellij-third-party` against the DS card *Long history* was not run.** Low.
  - The running app with that repository could not be started in the unattended run; widget tests cover the paint and the math only.
  - **Follow-up:** Ralph's look at the running app (or a Marionette run) compared with `design_system/components/graph/long-history.card.html`.
  - **2026-11-07, console session (Marionette, catalogue Long history):** the minimap matches the card — width by columns, year sections with zigzag breaks, the sticky year once the band leaves the top (at the very top the Today pill covers it, as in the prototype `graph-view.jsx:585-587`), scrolling with the canvas; left: the canvas's torn strip (≈ 10 000 px down, out of reach for Marionette swipes; widget tests cover its paint) and the real `dart-intellij-third-party` run (Ralph).
  - **2026-11-07, Ralph (his look at the running app):** the "Yesterday" day pill was cut off by the glass card. Decided: it reaches out of the card to the left (10.31 item 6 after all; the prototype's `.gmini` does not clip either) — the pills are painted in their own layer above the glass, pointer-transparent (`graph_minimap.dart` `_pills`), every pill's right edge on the label column; checked in the catalogue (Long history).
  - **2026-11-07, Ralph (screen recording on `jj`):** while scrolling, the minimap's day labels under the sticky year and around the pill swapped with their neighbours ("Oct 9" ↔ "Oct 8", "Aug 23 / Aug 14" ↔ "Aug 22 / Aug 13") and so jumped up and down. Cause: the 18 px thinning ran in strip y from −99 and let the sticky year and the pill break its chain, so which labels survived depended on the scroll offset (the prototype `graph-view.jsx:543-548` does the same). Fixed: thinned in content y from the first label; the sticky year, the pill and the hover line only hide what they cover (`graph_minimap.dart` `_OverlayPainter.paint`); witness `graph_minimap_test.dart` "scrolling never trades a day label for its neighbour"; checked with Marionette in the running app on `jj` (31 one-pixel steps: top and pill rows stay put).

## Surfaced in Story 11.18 (bmad-build-auto, 2026-11-06)

- **The Marionette witness for Settings › Remotes against the DS card "Settings — Remotes and config file" was not run.** Medium.
  - The catalogue / app needs a long-lived `flutter run`, which the unattended run could not hold; `app/lib/src/features/settings/remotes_group.dart` is covered by widget tests only, and the new `ClipRRect` in `SettingsGroup` (`settings_widgets.dart`, every Settings group) is unchecked visually.
  - **Follow-up:** a Marionette run of the Widgetbook Settings use case (or the app) compared with `design_system/components/settings/remotes-config.card.html` (rows, a form with a refusal, the Remove sheet).
  - **2026-11-07, console session (Marionette, catalogue Settings window):** the list (rows, push URL line, `•••` credentials, Add remote…, Fetch from / Push to) and the empty Add form match the card; jj's refusal texts now come from Rust and the parity oracle witnesses 11 of them against jj 0.47 (`crates/zanshin-parity/tests/oracle/remote_refusals.rs`); left: a refusal and the Remove sheet seen in the window — the second window stops repainting while unfocused, so Marionette cannot drive it unattended (Ralph).

## Surfaced in Story 11.19 (bmad-build-auto, 2026-11-06)

- **The Config file page and the resizable Settings window were not checked in the running app.** Medium.
  - No Marionette run against `design_system/components/settings/remotes-config.card.html` (column 3); the window binding (`_bindWindow`/`_windowChanged` in `app/lib/src/features/settings/settings_window.dart`: minimum 620 × 420 after the first frame, height following the tab, filling after a user resize, `setConstraints` with no maximum) and the runner's `userSized` handling (`app/macos/Runner/WindowFrameStore.swift`) have no automated test; only `SettingsHeightFollower` / `NaturalHeight` are unit-tested.
  - **Follow-up:** run the app, open Settings › Edit… on both tabs, resize from every edge, zoom, switch tabs before and after a resize, compare with the DS card.
  - **2026-11-07, console session (Marionette, catalogue):** found and FIXED a crash — the follower's `setConstraints`/`setSize` ran inside post-frame callbacks, the native resize re-entered the frame (`schedulerPhase == idle` assertion), the window stayed at 420 and the tab's reads never landed (no path, no Edit…); they now wait for the frame to end (`settings_window.dart` `_bindWindow`). Seen after the fix: the window grows to the 740 cap, path and Edit… on both tabs. The Config file page also got the DS text menu on right click (Ralph). Left: the editor page, resizing and zoom by hand (Ralph).

## Surfaced in Story 11.20 (bmad-build-auto, 2026-11-07)

- **Density and Zoom were not checked in the running app, and their native window behaviour is untested.** Medium.
  - No Marionette run per density and zoom against `design_system/components/settings/density.card.html` and `settings.card.html`. Unexercised: the native View menu's ⌘+ (`CharacterActivator('+')` in `app/lib/src/features/shell/app_menu.dart`); engine `setConstraints`/`setSize` growing windows on a zoom change (`app/lib/src/features/window/app_windows.dart` `zoom` setter); the removed native `minSize` (`app/macos/Runner/MainWindowChrome.swift`); a restored frame grown to the zoomed minimum (`WindowFrameStore.swift` `.full` restore, which assumes `contentMinSize` is set before `restore` runs). Widget tests cover the Dart side only.
  - **Follow-up:** run the app; switch Density in Settings and compare one window per density with the DS cards; step Zoom 90→150 with ⌘+ ⌘= ⌘− ⌘0; check the windows grow and shrink, the traffic lights and the bar, and menus/drags at 125 %; relaunch at 150 % with a frame saved at 100 %.
  - **2026-11-07, console session:** the General tab's Density ("Space between rows and cards. Text keeps its size.") and Zoom rows render as the Settings card; nothing switched (the unfocused window does not repaint for Marionette); left: everything above (Ralph).

## Surfaced 2026-11-07 in the Dart architecture review (console session)

The review's Phases 0–3 are Stories 11.24 and 11.25 (`_bmad-output/initiative-zanshin/research/technical-dart-architecture-di-boot-review-2026-11-07.md`); its optional Phases 4 and 5 are here.

- **`zanshin_ui` imports the persisted settings model, and `zanshin_settings` imports the UI library.** `AccentSource` in `zs_appearance.dart:6`; `ThemeMode` from `material_ui` in the settings model. Low.
  - Review §4, Phase 5. 11.14 kept this on purpose (its non-goal "Moving `AccentSource` out of `zanshin_settings` or `ShellTheme` out of `zanshin_shell`").
  - **Proposal:** (a) the design system defines its own accent type and the app maps the setting onto it; the settings store their own theme enum. (b) Leave it (recommended: it does not hurt today).

## Surfaced in Story 11.24 (bmad-build-auto, 2026-11-07)

- **The running-app witness of Story 11.24 (Marionette) was not run.** Low.
  - The unattended run allows foreground commands only, so `flutter run -d macos` cannot stay up beside Marionette (and the app would reopen this machine's last project). Widget tests cover the wiring: menu Find through `ProjectsSearchFocus`, the Projects sidebar through `AppWindowActionsScope`, `ActiveGraph` publish/clear, one `ActiveGraph` / one `ProjectsSearchFocus` in main.dart's DI graph.
  - **Follow-up:** run the app: a project opens and View/Change act on its graph; Edit › Find focuses the Projects search while Projects is key; Settings opens from the capsule and from the Projects window (Settings… and Set identity…); jj log Configurations shows the graph's revsets; Help › jj Documentation opens the browser.

## Surfaced in Story 11.25 (bmad-build-auto, 2026-11-07)

- **The running-app witness of Story 11.25 (Marionette) was not run.** Low.
  - The unattended run allows foreground commands only, so `flutter run -d macos` cannot stay up beside Marionette, and the app would reopen this machine's last project (a real repository's snapshot). Widget tests cover the wiring through the test component (`app/test/helpers/test_component.dart`): the four window contents over one session, store and graph; ⌘Q through the close guards; the stored zoom; the theme mirror.
  - **Follow-up:** run the app: it starts and reopens the last project; a project switch with unsaved jj log Configurations asks "Discard changes?"; so does ⌘Q, which then cancels or quits; a theme switch in Settings restyles every open window's chrome (the mirror now runs once at start, then on each theme change, from `WindowAppearanceSync`); a window opened while Zanshin is in the background (e.g. the first window after switching away during a slow boot) shows the persisted theme's chrome, not the system's — the plugin applies the last choice when a window becomes key (review 2026-11-07); View › Zoom In grows the window minimums as before.

## Surfaced 2026-11-08 in the DI conversion (console session)

- **`app/pubspec.yaml` overrides inject_generator with a local path.** Low.
  - The fix for the typedef-provider clash (inject.dart_new Story 9.5) is not on pub.dev yet. A checkout without `../../inject.dart_new` cannot resolve the app's dependencies.
  - **Follow-up:** remove the `dependency_overrides` block once that generator is published.
- **inject_generator does not find a generated factory that is injected into an `@inject` constructor.** Low.
  - `discoverAssistedFactories` (`inject.dart_new/packages/inject_generator/lib/src/analysis/dependency_discovery.dart:151-196`) scans component getters and module providers' parameters only. `ProjectScope` got "No binding found for type 'OperationChangesModelFactory'"; `ProjectModule.operationChanges` works around it.
  - **Follow-up:** a story in inject.dart_new — or leave it.

## Surfaced 2026-11-09 in Ralph's look at the running app (console session)

- **git-graph as a replacement for the layout: looked at and declined (Ralph agreed).** `gleisbau` needs a `git2::Repository`, removes commits on no branch and has one text row per commit, so it could replace only the column assignment.

## Surfaced in Story 10.32 (bmad-build-auto, 2026-11-12)

- **The DS word-mark parser and its hand-copied bundle blocks have no automated check.** Low.
  - `zsDiffLine` / `zsDiffText` (`design_system/components/content/DiffView.jsx`) and their copies in `_ds_bundle.js` were checked once with a scratch node script; the repo has no JavaScript test harness, and the parity tests cover tokens and component names only.
  - **Follow-up:** none until the DS gets a script check; the Content card shows the marks at each republish.

## Surfaced in the fix-up run after the story loop 5.9 (bmad-build-auto, 2026-11-12)

- **The app may quit before a queued settings write reaches the disk: no quit path waits for `SettingsStore`'s write queue.** Medium, unverified.
  - `answerExitRequest` (`app/lib/src/app/app_exit_handler.dart:13-22`) closes the worker and exits; `AppWindows` calls `unawaited(exitProcess())` (`app/lib/src/features/window/app_windows.dart:202,507`). A fire-and-forget write started just before (a zoom step, the open project on the last close) is not awaited; the atomic rename prevents a corrupt file, not a lost write. Spec `spec-loop-5-9-fixup-settings-write-teardown-race.md`.
  - **Follow-up:** check whether a write is queued on the quit path and whether the engine ends the process before it lands; if so, await `SettingsStore.settled` (now `@visibleForTesting`) before exiting.
- **Plain tests that delete the settings folder with an async `delete` may race a write still in flight, like the `deleteSync` teardowns this run fixed.** Medium, unverified.
  - `app/test/app/app_window_coordinator_test.dart:75`, `app/test/features/projects/project_session_test.dart:40-43`, `project_registry_test.dart:18`, `boot_module_test.dart:41`, `floating_shell_view_model_test.dart:18-19`, `window_appearance_sync_test.dart:22-24`, `zanshin_app_view_model_test.dart:30-32`. Out of this run's `deleteSync` scope; none was shown to end with a write in flight. A lost race also lets `_write`'s `parent.create(recursive: true)` recreate the deleted folder.
  - **Follow-up:** check each for a fire-and-forget write at the end of a test; where one exists, add `addTearDown(() => store.settled)` after the store is created.

## Surfaced in the fix-up run after the story loop 5.11 (bmad-build-auto, 2026-11-13)

- **The coverage gate may count hits from instrumented builds of older source, so a line can read as covered (or uncovered) at the wrong line number.** Medium (unverified).
  - The unreachable brace in `Walk::resolved_hunks` (`crates/zanshin-jj/src/hunks.rs`, line 1040 at 8ed9991e) already had 0 hits in a clean `cargo llvm-cov -p zanshin-jj` at 8ed9991e, yet Story 5.10's gate reported hunks.rs at 100%. In this run, `cargo llvm-cov` without `clean --workspace` merged a stale zanshin-jj object (old line numbers) and reported 0-hit lines on blank lines. `crates/xtask/src/tasks/lcov_union.rs` takes the per-line maximum and cannot tell a stale input.
  - **Follow-up:** check whether `cargo make coverage` can pick up stale objects or profiles (cargo half and the FFI cdylib under `.dart_tool/hooks_runner`); if so, clean them first or reject an input whose source revision differs.

## Surfaced in the inspector review (console session, 2026-11-14)

Ralph and Claude went through the inspector point by point; each point was checked against the code. The decisions became Stories 10.35-10.39 (epics.md, sprint-status.yaml). Two gaps came up besides them:

- **The backend plans an absorb row for every drop target, which the app never shows.** Low.
  - `crates/zanshin-jj/src/drop_actions.rs:433-439` runs `plan_absorb` for each drop; `app/lib/src/features/graph/graph_drag.dart:255-262` maps no `DropVerb.absorb`. Ralph decided on 2026-11-14 that absorb is not offered by drag and drop (Story 10.36).
  - **Follow-up:** none required; remove the row from the drop actions if drag latency ever matters.

## Surfaced in Story 10.37 (bmad-build-auto, 2026-11-14)

- **The new "Reset view state" row in Settings › Project was not checked visually through Marionette or against the DS cards.** Low.
  - `app/lib/src/features/settings/project_tab.dart` adds a "View state" group with a `ZsButton` row; only widget tests cover it (`settings_window_test.dart`). The unattended run had no running app or catalogue session.
  - **Follow-up:** open Settings › Project in the catalogue or the app, check the row's look against the DS settings cards, and confirm the reset clears the open graph's stacks at once.

## Surfaced in Story 10.39 (bmad-build-auto, 2026-11-14)

- **The file rows, folder rows, tree/flat switch, menus and copyable diff path were not checked through Marionette against the mock-up and the DS cards.** Low.
  - The unattended run had no catalogue session; widget tests cover the behaviour. The catalogue has Graph › Inspector › Tree, Long path (460), File menu and Line menu (`app/widgetbook/folders/graph.dart`).
  - **Follow-up:** compare those use cases with `design/Inspector Study.html` and the DS cards through Marionette.
  - **2026-11-15, console session after Story 10.40:** Tree (joined folders, counts, checkboxes) and File menu checked; a click on the File menu's own canvas now closes it (Story 10.40 item 2); left: Long path and Line menu.
- **No test shows that a successful login-shell adoption stores the environment that editor detection and launching use.** Low.
  - `_adopted ??= variables` in `adoptLoginShellEnvironment` (`packages/zanshin_core/lib/src/environment/login_shell_environment_result.dart`) is untested: a real adoption installs a process-global Rust environment that would leak into other test files.
  - **Follow-up:** none, unless a test can adopt in a process of its own.

## Surfaced in the closing run of Story 10.41 (bmad-build-auto, 2026-11-15)

- **A move whose halves lie in two different exact hunks may leave one hunk's block with no row, so it is dropped and a pick of the other hunk commits half the move.** High if real; unverified.
  - `diffBlocks` (`app/lib/src/features/graph/inspector_diff.dart`) skips a block with no ignoring line and no listed line; the closing run's merge works per block only. It needs every line in the dropped hunk's range to stay matched under `-w` while the alignment crosses the context between the hunks — usually the crossed lines turn into `-w` changed lines in the first block.
  - **Follow-up:** build a real-repo fixture where `diffBlocks` returns fewer blocks than the exact hunks while the `-w` read still differs; if it exists, keep such a hunk as a block (or tie it to its partner hunk).

## Surfaced in the second 9.60 / 11.28 leftover run (bmad-build-auto, 2026-11-16)

- **A clone's preset write and the config verbs still report a secure-config fault and a save fault as `jj.config_error`, where the CLI raises an internal error and a user error; the conversion's `trunk()` alias step now splits them as the CLI does.** Low.
  - `crates/zanshin-jj/src/creation.rs:469-477` (`write_repo_presets(|| new_repo_config_file(..))?` → `RepoError::Config` for every fault; pinned by `a_clone_failing_after_the_fetch_keeps_the_workspace`, `tests/it/creation_warnings.rs:356`); `config_cmd.rs` `create_path` / `save_config_file` → `ConfigCmdError::Config`. The CLI: `From<SecureConfigError>` internal error, `From<ConfigFileSaveError>` user error (`cli/src/command_error.rs:409-413,951-955` @ v0.47.0). The texts already match the CLI's since this run.
  - **Follow-up:** give the clone the conversion's three-way split (`new_repo_config_path` + `load_config_file` + save) and map the config verbs' two faults to the codes the conversion uses; update that test.
- **Workspace load and creation config faults keep the code `jj.config_error` although the CLI labels them `Internal error:` (load, creation working-copy fault) or `Error:` (creation backend fault).** Low.
  - `crates/zanshin-jj/src/config.rs` `load_config_fault` / `init_config_fault` now carry the CLI's text ("The repository appears broken or inaccessible", "Failed to read the tree state settings", "Failed to access the repository" + `Caused by:`), but `RepoError::Config` / `jj.config_error`; the conversion's secure-config fault, the same CLI class, is `jj.jj_lib_error`.
  - **Follow-up:** none, unless the UI should tell a broken repository from a broken config; then map these to `jj.jj_lib_error` as the conversion does.
- **A malformed or unreadable `config-id` still reads "<id_path>: invalid config ID (expected 20 ASCII hex characters)" / "<id_path>: <io error>", where the CLI prints "Internal error: Failed to determine the secure config for a repo" / "Caused by: Found an invalid config ID" (probed with the pinned binary, 2026-11-16).** Low.
  - `crates/zanshin-jj/src/config.rs:544-554` (`secure_config_path`, checked before jj-lib runs); `config_cmd.rs:852-856` (`io_error`).
  - **Follow-up:** render these as jj-lib's `SecureConfigError` and the CLI's message (`secure_config_error`), pinned by an oracle witness with a broken `config-id`.

## Surfaced in Story 11.29 (bmad-build-auto, 2026-11-16)

- **The Widgetbook state "Push sheet › Refused with hints" and the hint tooltips on the error toasts were not checked in the running catalogue against the DS in Paper and Night.** Medium (unverified).
  - The unattended run allows only synchronous commands; widget tests pin the text, the order and the tooltips. `app/widgetbook/folders/sync.dart` (`_Sheet.refused`); `sync_model.dart` / `home_page.dart` toast `tooltip`.
  - **Follow-up:** a console session opens the state and an error toast with hints through Marionette in Paper and Night and compares them with the DS error note and toast.
  - **2026-11-16, console session:** "Push sheet › Refused with hints" checked through Marionette in Paper and Night — the hints sit one per line under the context in the existing error note and under the change row, no layout change (no commit needed); left: the toast tooltips, which need a hover Marionette cannot do — a manual hover check in the app.
  - **2026-11-16, console session (Computer Use, throwaway home):** the fetch-failed toast's tooltip shows the full text, the `Caused by:` caret diagram and jj's revsets hint on hover — done; the push-failed toast uses the same tooltip path (not hovered). Open as its own item below.

## Surfaced in the closing run of Story 10.50 (bmad-build-auto, 2026-11-17)

- **The design system has no Code font and Code size rows in Settings › General › Diffs; no sync entry covers the Inspector Extras Study's section 5.** Low.
  - `design_system/components/settings/settings.card.html:43` lists Layout, Changed words, Inline changes and Context lines only; #31 covers the study's sections 1–3, #32 section 4; Story 10.50 built the rows in the app (`general_tab.dart`) under "no DS change".
  - **Follow-up:** a DESIGN-SYSTEM-SYNC entry through the `design-artifacts` skill: the two rows (the built-in "JetBrains Mono · built in" first, "11 pt · default", the missing-font label) on the Settings card and in the readme's Settings section.

## Surfaced in Story 12.2 (bmad-build-auto, 2026-11-20)

- **Tests that check what they check only because a call repeats (code unchanged, reasoned ignore on each call).** Low.
  - None of them passes by accident: in each the repeat is the point of the check (a cache, a fresh instance, a rebuild). No test was found that passes only because a value is read twice.
  - `app/test/features/graph/immutable_reasons_test.dart:57-65` — `reasons.reasonOf('op1', 'c1')` twice proves the cache, again after `invalidate()`.
  - `app/test/features/graph/graph_edges_test.dart:643-653` — `cache.geometryFor(...)` again for the request in flight and after routing.
  - `app/test/features/graph/graph_peek_test.dart:87`, `:98` — `peek(reasons)` builds a new widget each time; one instance would let Flutter skip the rebuild and the "cached per operation" check pass untested.
  - `app/test/features/graph/graph_gaps_test.dart:690`, `:697` — `canvasOf(tall())` builds a new `RecordedGraphLayout`; the new layout is what closes the callout.
  - `app/test/features/graph/graph_transition_test.dart:220`, `:226` — two `chainLayout(6, cols: 3)` calls: an equal but distinct layout lands.
  - `app/test/features/graph/recorded_graph_layout_test.dart:82` — two `recording(...)` calls show two layouts never share a version.
  - `app/test/features/graph/graph_search_index_test.dart:95`, `:97` — two equal `remoteBookmark(...)` rows from separate calls; one instance could hide a dedupe that works by identity only.
  - `app/test/features/graph/repo_graph_source_test.dart:211`, `:221` — the request is built again after the repo changed.
  - `app/test/features/projects/project_window_title_test.dart:49`, `:53` — a new `titled(...)` widget makes `ProjectWindowTitle` run its update.
  - `app/test/features/shell/shell_layout_test.dart:134`, `:136` — `_layout(1192)` built twice to show two builds are equal and hash the same.
  - **Follow-up:** none; listed so Ralph knows these ignores guard what the test checks.

## Surfaced in Story 12.3 (bmad-build-auto, 2026-11-20)

- **Note: the shell controller holds the panels' exit memory.** Low.
  - `ShellPanels` is stateless now; the last panel and flyout item for their exits live in `ShellController.shownPanel` / `shownFlyout`. Unlike the old `State` they survive a remount of `ShellPanels`; a stale item only mounts a closed `ZsPresence`. `ShellEnterExit` (public, `pinned_panel.dart`) is shared by `ShellPanelMotion` and the shell's fade.
  - **Follow-up:** none unless Ralph wants no view memory in the controller (then `ShellPanels` keeps a `State` with an ignore).
- **Note: the push sheet's result rows are their own widget type.** Low.
  - The plan rows (`_Row`) and the result rows (`_ResultRow`) are now two widget types around the shared `_RowShell`, so on the switch to done the rows mount anew; a `ZsCheckbox` that animated a value change on that switch now shows its final state. Tests are unaffected.
  - **Follow-up:** none unless the switch looks different in the catalogue.
- **inject.dart generator: an inline function type in an `@assisted` parameter is written without import prefixes.** Low.
  - The graph's factory for `ProjectGraphHost` emitted `Widget Function(BuildContext, ProjectGraphSlots)` unprefixed, which does not compile in `main.inject.dart`. A typedef (`ProjectGraphSlotsBuilder`) works around it. `dart analyze` does not see it because generated files are excluded.
  - **Follow-up:** fix in inject.dart's generator; the typedef can stay. Decided 2026-11-21 (Ralph, console session): a session of its own in the inject.dart repo fixes it (proposed 2026-11-21; it needs the stable Flutter channel, which Ralph switches).
  - **2026-11-21, inject.dart session:** fixed in `inject_generator` (`_buildTypeRef` got a function-type branch; new golden fixture `synthesized_function_type_assisted.dart`), commit `149a3ac` on branch `claude/assisted-fn-type-prefix-0053dc` in the inject.dart repo, unsigned, not pushed or merged; all 841 generator tests pass on the current SDK, no channel switch was needed. Left: Ralph reviews and merges it; inline record types in an `@assisted` parameter have the same bug; Zanshin's typedef can stay.
  - **2026-11-21, Ralph (console session):** the record types are fixed in the same branch first, by the same inject.dart session (handed over the same day); then Ralph reviews and merges the branch.
  - **2026-11-21, inject.dart session:** record types fixed in commit `92ab108` on the same branch (on top of `149a3ac`; new golden fixture `synthesized_record_type_assisted.dart`), unsigned, not pushed; all 843 generator tests pass. Left: Ralph reviews and merges the branch.

## Surfaced in Story 12.4 (bmad-build-auto, 2026-11-21)

- **Note: the six Settings widgets carry `@assistedInject`, their factories are unused.** Low.
  - `SettingsConfigFilePage`, `SettingsAuthorFact`, `SettingsGeneralTab`, `SettingsImmutablePage`, `SettingsProjectTab`, `SettingsRemotesGroup`: every parameter `@assisted`, callers keep passing `vm`, as 12.3 did for `AppMenuBar`. Generated: `config_file_page.factory.dart`, `general_tab.factory.dart`, `immutable_page.factory.dart`, `project_tab.factory.dart`, `remotes_group.factory.dart`.
  - **Follow-up:** none.

## Surfaced in Story 12.9a (bmad-build-auto, 2026-11-21)

- **Note for Story 12.9b: `ZsHoverPressBuilder`'s builder takes named flags.** Low.
  - `builder(context, hovered: …, pressed: …)` instead of the spec's positional `builder(context, hovered, pressed)`: the lint set enables `avoid_positional_boolean_parameters` and has no ignore for it.
  - **Follow-up:** none now; `_CollapseButton`, `_ClearButton`, `_ListItem` and `_MaskRow` take the named form when Story 12.9b moves them onto the builder.

## Surfaced in the console session after the Epic 12 loop (2026-11-21)

- **An `inject_lints` rule that reports a `Widget`, `State` or `BuildContext` field in a controller.** Low.
  - It would catch the pattern above in later stories; a class that is neither a widget nor a `State` (a `ChangeNotifier`, a `Listenable`) with a field of one of these types.
  - **Follow-up:** Ralph decided (2026-11-21): build it in Ralph's lints repo together with the two planned `assistedInject` rules, after the Epic 12 loop.

## Surfaced in Claude's real-app check after the Epic 12 loop (console session, 2026-11-21)

- **Note: Story 12.9b's two unchecked oddities, checked in the real app.** Low.
  - The redraw stall after the Settings window opened did not occur: the project window and Settings both repaint while the other is open. The arrow-key focus move is the first item above.
  - **Follow-up:** none.

## Surfaced in the console session about unsigned commits (2026-11-22)

- **Zanshin writes no `args` attribute into its operations.** Low.
  - Seen while tracing the pushes above: CLI operations carry `args: jj …` in `jj op log`, Zanshin's carry nothing.
  - **Follow-up:** none. Ralph decided (2026-11-22): leave it, as ADR-0003 says (Zanshin has no command line).

## Surfaced in Story 10.27 (bmad-build-auto, 2026-11-26)

- **The diff drag's look was not checked in the running app.** Low.
  - Unattended run with targeted checks only: the diff ghost (status box, label or hunk symbol, ±), the lifted file rows and hunks, and the source card's dashed "from" border were not compared with the DS cards (DragGhost, FileRow / DiffHunk `lifted`, ChangeCard `is-drag-from`) through Marionette; widget tests pin values only (`app/lib/src/features/graph/graph_view.dart`, `inspector_file_row.dart`, `inspector_diff_hunk.dart`, `render_graph_card.dart`).
  - **Follow-up:** a console-session Marionette check of a file and a hunk drag over a card.
- **The hunk drag source is the part's checkbox cell, a marked proposal.** Low.
  - Story 10.27 names "a hunk header, whose grip shows on hover"; Story 10.43 removed the header and its grip (DS `DiffHunk` lost `onGrab`), so the part's hover-revealed checkbox cell starts a hunk drag (spec Design Notes); a click still toggles the part.
  - **Follow-up:** Ralph confirms the handle, or a design round places a grip.

## Surfaced in the closing run of Story 10.27 (bmad-build-auto, 2026-11-26)

- **No test shows that a drag of more than one hunk drops the hunk's symbol.** Low.
  - `diffDragOf` keeps the symbol only when `part != null && what.hunks == 1` (`app/lib/src/features/graph/graph_inspector.dart:1239`); no test asserts `symbol` is null when a part drag carries the whole selection, so removing that guard fails nothing.
  - **Follow-up:** in the Story 10.27 `diffDragOf` test, pass a symbol to the part drag that returns the selection and expect `symbol` null.

## Surfaced in Story 11.30 (bmad-build-auto, 2026-11-27)

- **The sign-on-push warnings were not checked in the real app or against the DS.** Medium (unverified).
  - Unattended run: no real push with `git.sign-on-push` and the `test` backend on a throwaway repo (tag, notice, Push sheet's skipped list, toast that stays); the catalogue states "Push sheet › Sign-on-push skips immutable", "Create tag, leaves commits unsigned" and "Move picker, tag leaves commits unsigned" (`app/widgetbook/folders/sync.dart`, `graph.dart`) were rendered but not compared with the DS cards in Paper and Night.
  - **Follow-up:** a console-session Marionette run of both.

## Surfaced in Story 10.51 (bmad-build-auto, 2026-11-27)

- **The real-app witness (inspector open, narrow graph, the @ card stays clickable) and the Paper/Night check of the new DS states were not run.** Medium (unverified).
  - Unattended run, no Marionette session; `graphPeekPosition` / `graphTooltipPosition` are unit-tested with synthetic rects (`app/test/features/graph/graph_peek_test.dart`), the tag circle and conflict rows in widget tests; the canvas's unobscured area with the inspector open (`app/lib/src/features/graph/graph_canvas.dart`) is only settled in the running app.
  - **Follow-up:** a console-session Marionette run of Ralph's screenshot case, plus the tag circle and the conflict rows against the DS `ChangeCard` / `FileRow` cards in Paper and Night.
  - **2026-11-28, console session:** checked in the running app on Ralph's repo — with the inspector open the @ peek opens beside the card and @ stays clickable; the tag circle and the card peek in Night and Paper; Reload with the new glyph toasts "Up to date". Left: the conflict rows (the repo has no conflicted change).

## Surfaced in Story 10.52 (bmad-build-auto, 2026-11-27)

- **The real-app witness (Ralph's recording repeated at 110 % zoom) and a look at both diff layouts in Paper and Night were not run.** Medium (unverified).
  - Unattended run, no Marionette session; the cause is confirmed from the Flutter SDK (`scrollable.dart` `_ScrollableSelectionContainerDelegate`) and Ralph's `settings.json` (`appearance.zoom: 110`), and the widget test copies lines 41–49 instead of 38–46 at 110 % without the fix — `app/lib/src/features/graph/diff_selection_scope.dart`.
  - **Follow-up:** a console-session Marionette run of Ralph's recording at 110 %, plus side-by-side sideways scrolling and the file list resize in the running inspector.
  - **2026-11-28, console session:** checked in the running app at 110 % zoom (Night) — a drag over lines 24–30 selects exactly 24–30; side by side scrolls sideways with the line numbers fixed; the files/diff divider resizes. Left: the diff layouts in Paper, and whether a double-click on the divider resets it (it did not visibly change the width).

## Surfaced in Story 10.53 (bmad-build-auto, 2026-11-27)

- **The real-app witness (discard a hunk on @ and below @, descendants keep their changes) and a Paper/Night look at Discard were not run.** Medium (unverified).
  - Unattended run, no Marionette session; real-repo tests in `app/test/features/graph/graph_actions_test.dart` and widget tests in `graph_inspector_test.dart` cover the behavior.
  - **Follow-up:** a console-session Marionette run of the witness and the composer against the Feedback Study in Paper and Night.
  - **2026-11-28, console session:** the look checked in the running app (Night) — with a whole file picked on a change below @ the hint row shows Discard and Cancel; on Discard the command line reads `jj restore -c kntpzpor root:analysis_options.yaml` in `--rem`; Cancel lets the composer leave without the commit form flashing. Left: a real Discard (not run on Ralph's client repo; the real-repo tests cover it) and the look in Paper.

## Surfaced in Story 11.32 (bmad-build-auto, 2026-11-28)

- **The real-app witness (moving down the inspector file list shows no tooltip on every row) and a look at the two Settings rows in Paper and Night were not run.** Medium (unverified).
  - Unattended run without a Marionette session; widget tests cover the timing, the cut rule and the Settings rows.
  - **Follow-up:** a console-session Marionette run of the inspector file list and Settings › General in Paper and Night.

## Surfaced in Story 11.33 (bmad-build-auto, 2026-11-28)

- **The two-display witness was not run: the real app with the project window on another display, and an open Settings called again from display A.** Medium (unverified).
  - Unattended run on one display; the XCTests stand in for another display with a dialog on no screen, so the branch where both windows are on different real screens never ran.
  - **Follow-up:** a console-session check on two displays (Settings, Projects, jj log Configurations, Push).

## Surfaced in Story 11.34 (bmad-build-auto, 2026-11-28)

- **The real-op witnesses (track then push as two operations, Undo takes back only the push, the real app with a bare remote and a second clone) are not exercised beyond fakes.** Medium (unverified).
  - Model and widget tests check the order of `FakeRemoteSync.log` entries; `RepoRemoteSync.trackTags` / `rename` never run against a repository; the story's real-app witness was not run unattended.
  - **Follow-up:** a console-session run on a throwaway repo with a bare remote: a new bookmark pushes without Track; a same-name bookmark pushed by another clone shows the diverged note; Undo after a track+push takes back the push.
  - **2026-11-29, console session:** run on a throwaway repo with a bare remote: a new bookmark pushes without Track; an untracked same-name bookmark is tickable, the footer shows its `jj bookmark track` line, and track and push are two operations in that order; the push toast's Undo goes back to the track operation, so the tracking stays. Left: the diverged note with a second clone.

## Recorded in the console session of 2026-11-29 (Ralph accepted these limits)

- **The tooltip hide time closes every open tooltip, not only its own, and starts the warm window.** Record.
  - `ZsTooltip`'s hide timer calls `RawTooltip.dismissAllToolTips()`: `RawTooltip` has no dismiss for one tooltip, and only one hovered tooltip shows at a time.
  - **Follow-up:** none.
- **Opening the card menu forgets which tooltips the hide time already hid.** Record.
  - The pointer-down that opens the menu reaches `RawTooltip`'s global pointer route, which clears its hover state; a tooltip hidden by its hide time can show again on the next enter.
  - **Follow-up:** none.
- **A row that becomes cut under a resting pointer shows no tooltip until the pointer enters again.** Record.
  - `InspectorCutTooltip` adds the tooltip after layout; `RawTooltip` shows only on a mouse enter, so a pointer already resting on the row gets none.
  - **Follow-up:** none.
- **A dialog opened again while its project window is minimised stays on its own display.** Record.
  - The follow rule (`WindowFrameStore.swift`) moves a dialog to the visible project window's display; a minimised project window is not visible, so the dialog stays.
  - **Follow-up:** none.
- **`ZsButtonSize.sm` stays 30 pt.** Record.
  - The proposal to make it 26 pt rested on a wrong reading: the DS Button's `sm` is 30 (`--control-md`; `components/actions/actions.css:1`, `Button.jsx` adds no class for `sm`), and the name popover uses `<Button size="sm">` (`components/menus/ref-sheets.card.html:60`). Only the icon-only menu button uses `--control-sm`.
  - **Follow-up:** none.

## Surfaced in Story 13.6 (bmad-build-auto, 2026-11-30)

- **No test asserts the per-command text of the worker's invalid-handle warning.** Low.
  - `packages/zanshin_core/lib/src/worker/zanshin_worker.dart` `_withHandle` / `_lookUp` take the command name as a string literal; no test captures the `zanshin.worker.isolate` log. All 96 literals match their handler today.
  - **Follow-up:** none unless the log text matters; then a test that captures the worker log for one unknown-handle command per family.
