---
stepsCompleted: ['step-01-validate-prerequisites', 'step-02-design-epics', 'step-03-create-stories', 'step-04-wip-scope-rework-2026-05-17']
inputDocuments:
  - _bmad-output/planning-artifacts/prd.md
  - _bmad-output/planning-artifacts/architecture.md
  - _bmad-output/planning-artifacts/research/technical-zanshin-jj-flutter-dart-hooks-mcp-research-2026-05-15.md
project_name: 'Zanshin'
user_name: 'Ralph'
date: '2026-05-15'
last_revised: '2026-05-17'
scope: 'Rust workspace + FFI + MCP + build (unsigned) + minimal Dart bootstrap. Flutter UI explicitly OUT OF SCOPE. Distribution/release pipeline DEFERRED — see PRD § 4.7.'
posture: 'Code quality production-grade from day 1. Scope/release-readiness is WIP — breaking changes between WIP versions are allowed, callers update, no _v2 suffixes, no in-wire schema_version. See feedback-no-mvp-shortcuts in memory.'
---

# Zanshin - Epic Breakdown

## Overview

This document provides the WIP-scoped epic and story breakdown for Zanshin, decomposing the requirements from the PRD and Architecture decisions into implementable stories.

**Scope reminder:** This breakdown covers only the Rust workspace, FFI surface, MCP server binary, WIP build orchestration (producing an unsigned `.app` for local development), and the *minimal* Dart-side bootstrap (worker isolate, command bus, FFI handle management). Flutter UI (widgets, navigation, theming, accessibility, i18n) is Ralph's separate work and explicitly OUT OF SCOPE.

**WIP-scope rework (2026-05-17):** This document was revised to reflect the two-axes clarification — code quality stays production-grade from day 1, scope/release-readiness is treated as WIP. ~70 stories → ~38 stories. Distribution/release pipeline (Epic 8) collapsed to a single "build unsigned `.app`" story; schema-versioning machinery, performance budget enforcement, license-gate, codegen drift CI-gate, and a number of polish/quality stories are deferred. Sections below tagged with **WIP-rework** notes indicate stories that were shrunk or refocused; deleted stories are entirely removed. See the `posture` field in the frontmatter for the underlying directive.

## Requirements Inventory

### Functional Requirements

#### `zanshin-jj` — JJ Adapter Crate (Section 4.1)

- **FR-JJ-1** (P0): Open repository at a given filesystem path; return opaque handle.
- **FR-JJ-2** (P0): Initialize new repository (with optional `--git` backend).
- **FR-JJ-3** (P0): Clone from remote URL (delegates to jj's Git-clone via jj-lib).
- **FR-JJ-4** (P0): Read working-copy status (changed files vs parent).
- **FR-JJ-5** (P0): Resolve revset string → list of change IDs.
- **FR-JJ-6** (P0): Read change metadata: ID, parents, description, author, timestamps, signed-by, conflict-state, anonymous-yes/no.
- **FR-JJ-7** (P0): Read operation log: list of operations with timestamps and command summaries.
- **FR-JJ-8** (P0): List bookmarks (local + remote-tracking) with their target change IDs.
- **FR-JJ-9** (P0): List remotes with URLs.
- **FR-JJ-10a** (P0): Mutating ops — essentials: `describe`, `new`, `edit`, `abandon`. Each goes through jj-lib only — no shelling to `jj` CLI.
- **FR-JJ-10b** (P1, 0.2): Mutating ops — advanced: `split`, `squash`, `rebase`.
- **FR-JJ-10c** (P2): Mutating ops — rare: `duplicate`, `restore`, `backout`.
- **FR-JJ-11** (P1, 0.2): Bookmark ops: create, move, delete, track, untrack, forget.
- **FR-JJ-12** (P0): Conflict ops: report conflict files in a change; call `jj resolve` after external edit.
- **FR-JJ-13** (P0): Remote ops: `git fetch` and `git push` with progress callbacks.
- **FR-JJ-13c** (P1, 0.2): Remote-change poll — `git ls-remote`-style ref advertisement diffed against the view's `<name>@<remote>` targets; read-only, no objects downloaded, no op-log entry. Powers a "something new on `origin`" indicator (Story 9.24).
- **FR-JJ-14a** (P0): Op-log op: `undo`.
- **FR-JJ-14b** (P2): Op-log ops: `op restore`, op-diff.
- **FR-JJ-15** (P1): Settings access: read/write `user.email`, `user.name`, signing key config, defaults.
- **FR-JJ-16** (P0, architectural invariant): Abstraction stability — any jj-lib API change is absorbed inside `zanshin-jj`; the public API of `zanshin-jj` stays stable so the FFI surface doesn't churn.

#### `zanshin-diff` — Diff Engine (Section 4.2)

- **FR-DF-1** (P0): Compute line-level hunks for a change (via jj-lib), then enrich with word-level diff using `imara-diff` (Histogram algorithm).
- **FR-DF-2** (P0): Emit syntax-highlight metadata per token using `tree-sitter-highlight`; language detection from file extension; plain-text fallback.
- **FR-DF-3** (P0): Output structured data (Hunks → lines → segments; each segment has `kind` (Equal / Added / Removed) and optional `syntax_class`), crossing the FFI boundary as **FlatBuffers** (*amended by [ADR-0001](../../docs/adr/0001-ffi-data-transport-flatbuffers.md)*; was "structured JSON").
- **FR-DF-4** (P0): Diff between any two revisions (revset-resolved).
- **FR-DF-5** (P0): Bundled tree-sitter grammars (Kern-Set, ~9): Rust, Dart, TS/JS, Python, Markdown, TOML, YAML, JSON, HTML. Unknown extensions fall back to plain text.

#### `zanshin-graph` — Commit-Graph Lane Assignment (Section 4.3)

- **FR-GR-1** (P0): Compute lane assignment for the full DAG using jj-lib's `default_index` / `dag_walk`. Strategy: "straight branches" (pvigier-style). (*Amended 2026-09-26 (prd.md): the commit-graph view draws the design's layered layout, computed in Dart on the worker isolate (Story 4.11); jj-lib supplies the topology (4.10).*) (*Added 2026-09-28 (prd.md): linear runs can collapse into stack nodes; columns always come from the ungrouped layout (Stories 4.13, 10.17).*)
- **FR-GR-2** (P0): Output structured data (rows with `lane`, `edges_below`, `color_idx`), crossing the FFI boundary as **FlatBuffers** (*amended by [ADR-0001](../../docs/adr/0001-ffi-data-transport-flatbuffers.md)*; was "structured JSON"). (*Amended 2026-09-26 (prd.md): the FFI carries the whole revset's topology as scalar vectors + CSR (Stories 4.10, 4.12); the layout never crosses the FFI (4.11).*)
- **FR-GR-3** (P0): Full lane-cache computed on repo-open and on every `op_heads` change.
- **FR-GR-4** (P0): Render-slice API: given a row range, return the slice in O(slice-size). (*Amended 2026-09-26 (prd.md): row-range windowing is replaced, not built — the complete index-only topology per operation plus lazy content per visible page (Stories 4.10–4.12).*)
- **FR-GR-5** (P0): Performance: 10k-commit repo produces full lane-cache in < 1s (sub-budget of NFR-P-1). (*Amended 2026-09-26 (prd.md): the budget covers the topology call plus the Dart layout (Stories 4.10, 4.11).*)
- **FR-GR-6** (P2): Checkpoint-caching for very large repos (beyond 10k baseline).

#### `zanshin-ffi` — FFI Surface (Section 4.4)

- **FR-FFI-1** (P0): Single cdylib crate that re-exports `extern "C"` API of all internal crates. Dart Hooks build only this crate.
- **FR-FFI-2** (P0): Opaque handle types: repository handle, change-iterator handle, operation handle. Lifetime via `extern "C"` constructor/destructor pairs.
- **FR-FFI-3** (P0): Composite data for complex types crosses the boundary as **FlatBuffers** (single buffer; lone strings stay CString, scalars plain). No C struct mapping. *Amended by [ADR-0001](../../docs/adr/0001-ffi-data-transport-flatbuffers.md) — originally "JSON-serialized data".*
- **FR-FFI-4** (P0): Async signals from Rust to Dart via `NativeCallable.listener` (same mechanism for watcher events and progress notifications).
- **FR-FFI-5** (P0): `notify-rs` watcher subsystem inside `zanshin-ffi`: watches `.jj/repo/op_heads/heads/` (primary) and `.jj/repo/working_copy/checkout` (heartbeat).
- **FR-FFI-6** (P0): Watcher-event latency < 100ms (aligned with NFR-P-4 / FR-RX-1).
- **FR-FFI-7** (P0): Watchman-availability check API: returns installed? configured? `register-snapshot-trigger` set?
- **FR-FFI-8** (P0): Progress callback contract: long-running ops accept a `NativeCallable.listener` and emit `{operation, progress, message}` events.
- **FR-FFI-9** (P0): Error model: every `extern "C"` function returns either success-with-handle or a structured error code + message. No panics across the FFI boundary.
- **FR-FFI-10** (P0): Versioning — `zanshin_ffi_version()` returns build version + git SHA for Dart-side compatibility check.

#### `zanshin-mcp` — MCP Server Binary (Section 4.5)

- **FR-MCP-1** (P0): Standalone Rust binary using `rmcp`. Shares `zanshin-jj` crate (no FFI on MCP side).
- **FR-MCP-2** (P0): Stdio transport. Spawned by MCP hosts.
- **FR-MCP-3** (P0): Read tools: `status`, `log`, `show <rev>`, `diff <rev>`, `op_log`, `bookmarks`, `remotes`.
- **FR-MCP-4** (P0): Write tools: `describe`, `new`, `edit`, `abandon`, `split`, `squash`, `rebase`, `undo`, bookmark CRUD, `git fetch`, `git push`.
- **FR-MCP-5** (P0, quality gate): Tool descriptions accurate enough that LLM hosts pick correctly without trial-and-error. Each tool has one-line description + parameter docs + usage example.
- **FR-MCP-6** (P1, deferred to 0.2 per OD-10): Structured-data resources: revset → JSON.
- **FR-MCP-7** (P0): Bundled inside `Zanshin.app` (`Contents/Resources/zanshin-mcp` or platform-appropriate location). Path documented for MCP-host config.
- **FR-MCP-8** (P0): Standalone usability — `zanshin-mcp` works as a CLI binary independent of the GUI.
- **FR-MCP-9** (P0, architectural): Same-repo concurrency — when GUI and MCP server operate on the same repo, mutations from one are reflected in the other via the filesystem-watcher path. No IPC, no locking.

#### Build Orchestration (Section 4.6)

- **FR-BO-1** (P0): `cargo make build` produces a complete, signed, notarized `.app` bundle in `dist/`. Single command, no manual steps.
- **FR-BO-2** (P0): `cargo make test` runs Rust workspace tests + Dart-bootstrap tests + license compliance check.
- **FR-BO-3** (P0): `cargo make sign` and `cargo make notarize` as separate explicit targets.
- **FR-BO-4** (P0): `cargo make release` orchestrates: build → sign → notarize → assemble Sparkle appcast entry → tag git release → upload to GitHub Releases.
- **FR-BO-5** (P0): Dart Hooks (`native_toolchain_rust`) integrate so `flutter build macos` picks up the Rust artefact correctly.
- **FR-BO-6** (P0): Generated code (`ffigen` output, `cbindgen` headers) is committed. Build does NOT regenerate; separate target `cargo make codegen`.
- **FR-BO-7** (P0): Toolchain pinned: `rust-toolchain.toml` for Rust, Flutter/Dart versions documented at repo root.
- **FR-BO-8** (P0): Reproducibility — two builds of the same SHA on different machines produce byte-identical artefacts (modulo codesignature). Verified by a CI two-build-diff job.

#### Distribution & Release (Section 4.7)

- **FR-DR-1** (P0): Apple Developer ID codesigning of every binary (`.app`, embedded `zanshin-mcp`, Rust dylib). CI does not leak secrets.
- **FR-DR-2** (P0): Notarization via `notarytool`. Build fails if notarization fails. Stapled receipt embedded.
- **FR-DR-3** (P0): Sparkle-based auto-update. Signed appcast (`appcast.xml`) hosted on GitHub Pages (or equivalent), points at GitHub Releases artefacts.
- **FR-DR-4** (P0, privacy): Update check sends no user / repo identifying data. User-Agent only. No analytics.
- **FR-DR-5** (P0): GitHub Releases as primary distribution channel. Tag → CI auto-publishes release with `.app.zip` + (optional) `.dmg` + checksums + appcast update.
- **FR-DR-6** (P2): Homebrew Cask — deferred (OD-5).

#### Reactivity, Cross-Cutting (Section 4.8)

- **FR-RX-1** (P0): `.jj/repo/op_heads/heads/` change → Dart callback fires within < 100ms.
- **FR-RX-2** (P0): External file edit → Watchman → jj auto-snapshot → new op → op_heads change → callback. End-to-end latency < 500ms.
- **FR-RX-3** (P0): MCP-server mutation → same filesystem-mutation path → same callback. GUI consumers see no difference between GUI / MCP / CLI-origin changes.
- **FR-RX-4** (P0): Watcher recovers cleanly from temporary FS disturbances (network drives unmounting, Time Machine snapshots, etc.) without process restart.

### NonFunctional Requirements

#### Performance (Section 5.1)

- **NFR-P-1**: Repo open (incl. full lane-cache, op-log read) for a 10k-commit repo: **< 2s**.
- **NFR-P-2**: `zanshin-graph` render-slice API: O(slice-size), no full-cache scan per call. (*Amended 2026-09-26 (prd.md): no windowing — O(page) moves to the lazy content call; the topology is computed whole, index-only, once per operation.*)
- **NFR-P-3**: `zanshin-diff` output (FlatBuffers per [ADR-0001](../../docs/adr/0001-ffi-data-transport-flatbuffers.md); was JSON) for a 5k-line changed file: **< 500ms**.
- **NFR-P-4**: Watcher latency `op_heads → callback`: **< 100ms** (FR-RX-1).
- **NFR-P-5**: FFI handle create/destroy overhead: **< 1ms** per call.
- **NFR-P-6**: External-edit end-to-end refresh (Watchman → jj-snapshot → callback): **< 500ms** (FR-RX-2).

#### Reliability / Correctness (Section 5.2)

- **NFR-R-1**: No data loss is acceptable. All mutating operations route through jj-lib via `zanshin-jj`. No shelling to `jj` CLI. No string-parsing of jj output.
- **NFR-R-2**: Every Zanshin-initiated mutation must be visible and reversible in `jj op log`, indistinguishably from a CLI-initiated one.
- **NFR-R-3**: Rust panics never cross the FFI boundary — caught and converted to error codes (FR-FFI-9).
- **NFR-R-4**: MCP server failures produce structured MCP error responses, never crash the process.

#### Privacy / Telemetry (Section 5.3)

- **NFR-PRIV-1**: No telemetry. No analytics. No phone-home. Ever.
- **NFR-PRIV-2**: No automatic crash-reporting. Crash logs are local-only (`~/Library/Logs/Zanshin/`); user shares manually.
- **NFR-PRIV-3**: Update check (FR-DR-4) is the only outbound connection. User-Agent only; no identifying payload.
- **NFR-PRIV-4**: No third-party SDKs that contradict the above (Sentry, Crashlytics, Firebase, etc. excluded).

#### Licensing (Section 5.4)

- **NFR-L-1**: Project license — MIT (OD-2; relicensed Apache-2.0 → MIT 2026-06-20).
- **NFR-L-2**: Dependency policy — permissive only (MIT, BSD-2/3, Apache-2.0, MPL-2.0, Unlicense, CC0). Excluded: GPL (any), AGPL, LGPL, SSPL, custom non-OSI licenses.
- **NFR-L-3**: Enforcement — `cargo-deny` (Rust) + `pana` (Dart). CI fails on any forbidden license.

#### Distribution & Update (Section 5.5)

- **NFR-DU-1**: Codesigning — Apple Developer ID Application certificate, stored as encrypted CI secret, never logged.
- **NFR-DU-2**: Notarization — every release passes `notarytool` before publish.
- **NFR-DU-3**: Update mechanism — Sparkle 2.x (OD-3). Appcast signed; auto-update on user confirmation only (no silent installs).
- **NFR-DU-4**: Versioning — SemVer. 0.x pre-1.0; post-1.0 implies API/behaviour stability commitments for `zanshin-ffi` extern "C" API and MCP tool surface.

#### Build & Reproducibility (Section 5.6)

- **NFR-B-1**: One command — `cargo make build`. CI runs the same command.
- **NFR-B-2**: Generated code committed (FR-BO-6).
- **NFR-B-3**: Toolchain pinned (FR-BO-7).
- **NFR-B-4**: Cross-machine reproducibility verified by CI (FR-BO-8).

#### Supportability (Section 5.7)

- **NFR-S-1**: First-run / repo-open — Zanshin detects missing Watchman or missing jj-fsmonitor config and exposes the result via `extern "C"` API (FR-FFI-7).
- **NFR-S-2**: Diagnostics API — `extern "C"` function returns a structured FlatBuffers `Envelope` (*amended by [ADR-0001](../../docs/adr/0001-ffi-data-transport-flatbuffers.md)*; was "structured JSON") with jj-lib version, Watchman version, app version, OS version, repo path summary — clipboard-copyable.
- **NFR-S-3**: Crash on launch produces a local log in `~/Library/Logs/Zanshin/`.

#### Stability of FFI Contract (Section 5.8)

- **NFR-ST-1**: `extern "C"` API of `zanshin-ffi` is the external contract; once 1.0 ships, breaking changes require a major version bump.
- **NFR-ST-2**: jj-lib API churn is absorbed inside `zanshin-jj` (FR-JJ-16). Rest of workspace and FFI surface do not see jj-lib API changes directly.

### Additional Requirements

> Derived from Architecture decisions (AD-1..AD-7), Patterns (P-1..P-9), Anti-Patterns, and Important Gaps.

#### Architectural Decisions (binding)

- **AR-AD-1 (Error Envelope)** — *amended by [ADR-0001](../../docs/adr/0001-ffi-data-transport-flatbuffers.md)*: All faillible FFI functions return a FlatBuffers `Envelope { ok: bool; error: FfiError; data: Payload (union); }` as an owned buffer (`*mut u8` + len, freed via `zanshin_buffer_free`). Lone strings stay CString (`zanshin_string_free`); fixed scalars stay plain. Rust panics caught via `std::panic::catch_unwind` and converted to `error.code = "internal.panic"`.
- **AR-AD-2 (Handle Lifetime)** — *refined by [ADR-0002](../../docs/adr/0002-repository-state-model-warm-loader-reload-per-operation.md)*: Rust owns handles via `Box<T>`; Dart holds raw `*mut c_void` pointers. Lifecycle pairs `zanshin_X_open(...) -> *mut X` / `zanshin_X_close(ptr)`. Dart-side wrappers register `NativeFinalizer`. Single-threaded Rust-side access (no `Arc<Mutex<T>>`). **The repo handle is a warm `Workspace` *loader* + owner of the op-heads watcher — NOT a cache of repo state. Reads re-resolve to the latest operation (`repo_loader().load_at_head()`); they do not trust a long-lived in-memory `ReadonlyRepo`. Ownership / lifecycle / single-thread rules above are unchanged.**
- **AR-AD-3 (Wire Contract)** — *amended by [ADR-0001](../../docs/adr/0001-ffi-data-transport-flatbuffers.md)*: FlatBuffers `.fbs` files at `schemas/*.fbs` are the wire contract; `flatc`-generated accessors are committed on both sides. Typed accessors + the FlatBuffers `Verifier` are the correctness backstop. WIP: breaking changes in place, no in-wire `schema_version`, no `_v2` suffix.
- **AR-AD-4 (Worker Isolate Command Protocol)**: Commands (UI → Worker) are Dart `sealed class WorkerCommand` subclasses sent over `SendPort`. Responses are FlatBuffers byte buffers read via the generated typed accessors (ADR-0001). Correlation via `commandId` (incrementing int) + `Map<int, Completer<String>>`. Async events (watcher, progress) get separate `SendPort` per stream type.
- **AR-AD-5 (Watcher Coalescing & Backpressure)** — *refined by [ADR-0002](../../docs/adr/0002-repository-state-model-warm-loader-reload-per-operation.md)*: Use `notify-debouncer-full` with 50ms debounce window. Single bounded `tokio::mpsc` channel (capacity 256) → `NativeCallable.listener` dispatch. On channel-full: drop-oldest with `tracing::warn!`. Debouncer auto-rescans when watched path disappears/reappears. **The op-heads watcher is also the coherency trigger, not merely a UI notification: comparing the freshly-resolved op-id to the last-seen one is the staleness check. A missed event delays a refresh but cannot produce a silently-stale view, because no authoritative repo state is held.**
- **AR-AD-6 (MCP Server Process Model)**: `zanshin-mcp` is a single-repo process. Repo selected via `--repo <path>` CLI arg or CWD ancestor walk for `.jj/`. No runtime switching; no multi-repo within one process.
- **AR-AD-7 (Workspace Versioning)**: Workspace-wide single version (`[workspace.package] version = "0.1.0"`). External SemVer commitment (post-1.0) on `extern "C"` ABI of `zanshin-ffi` and MCP tool surface — not on internal crate APIs. No crates.io publishing in 0.x.

#### Implementation Patterns (binding)

- **AR-P-1 (FFI Naming)**: All `extern "C"` symbols use prefix `zanshin_` + snake_case, pattern `zanshin_<noun>_<verb>`. Constructor/destructor pairs share noun. Breaking changes append `_v2`, `_v3`.
- **AR-P-2 (Field Naming)** — *amended by [ADR-0001](../../docs/adr/0001-ffi-data-transport-flatbuffers.md)*: `snake_case` in the `.fbs` schemas. `flatc --dart` generates `lowerCamelCase` getters automatically — no `@JsonKey`. Schemas at `schemas/*.fbs` are source of truth.
- **AR-P-3 (Module Structure)**: `zanshin-ffi` layout per architecture document (lib.rs, repo.rs, diff.rs, graph.rs, watcher.rs, envelope.rs, handle.rs, ffi_strings.rs). Internal Rust crates stay pure `lib`. Dart shell layout: `lib/src/{ffi,worker,domain}/`, `hook/build.dart`.
- **AR-P-4 (Error Code Taxonomy)**: `error.code` is dotted lowercase string `<domain>.<reason>` (e.g., `jj.repo_not_found`, `internal.panic`). Registered in `docs/rust-error-codes.md`. Reasons never change after release.
- **AR-P-5 (Tracing / Logging)**: Rust uses `tracing` + `tracing_appender`. Sink: rotating files at `~/Library/Logs/Zanshin/zanshin.log.YYYY-MM-DD`. No console output in release builds. Spans per FFI call. `ZANSHIN_LOG=info` env override.
- **AR-P-5-MCP (MCP tracing discipline — Important Gap #3)**: `zanshin-mcp` MUST sink tracing to file only in **all** build modes, never stderr/stdout, because the binary is spawned via stdio by MCP hosts and stray output corrupts the protocol.
- **AR-P-6 (Generated Code Location)**: `crates/zanshin-ffi/include/zanshin_ffi.h` (cbindgen output, committed); `app/lib/src/ffi/bindings.dart` (ffigen output, committed). Regeneration only via `cargo make codegen`. CI gate `cargo make verify-codegen` re-runs codegen into tmpdir and fails on drift.
- **AR-P-7 (Test Layout)**: Rust unit tests inline; integration tests in each crate's `tests/`. Fixture repos committed at `test-fixtures/repos/` as `.tar.zst` (`tiny-3-commits`, `medium-1k-commits`, `large-10k-commits`), built once via `cargo xtask gen-fixture`. Watcher tests assert event arrival within 200ms. Dart tests boot a real worker isolate. FlatBuffers outputs checked via the generated typed accessors + `Verifier`; `insta` snapshots use a readable projection of the decoded buffer (ADR-0001).
- **AR-P-8 (Cargo.toml Hygiene)**: Shared deps via `[workspace.dependencies]`. Explicit `=x.y.z` pins for load-bearing pre-1.0 deps (`jj-lib`, `rmcp`, `imara-diff`). Caret for stable deps. `default-features = false` requires `# WHY:` comment. No `[patch.crates-io]` in 0.x.
- **AR-P-9 (Linter/Formatter)**: `rustfmt.toml` at workspace root (`max_width = 100`). `clippy::pedantic` crate-wide; CI runs `cargo clippy -- -D warnings`. Dart `analysis_options.yaml` based on `package:flutter_lints` + selected `very_good_analysis` rules. `dart format` enforced. No per-file license headers.

#### Anti-Patterns (banned)

- **AR-AP-1**: Don't shell out to the `jj` CLI from production code. All jj access via `zanshin-jj` → `jj-lib`.
- **AR-AP-2**: Don't parse jj CLI output strings.
- **AR-AP-3**: Don't add `extern "C"` functions outside `zanshin-ffi`. Internal crates stay pure-Rust `lib`.
- **AR-AP-4**: Don't introduce FFI abstractions (`flutter_rust_bridge`, `flutter_ffi_plugin`, etc.).
- **AR-AP-5**: Don't add upload-on-error logging frameworks (Sentry, Crashlytics, Firebase, datadog-agent).
- **AR-AP-6**: Don't add GPL/AGPL/LGPL/SSPL dependencies.
- **AR-AP-7**: Don't regenerate `bindings.dart` or `zanshin_ffi.h` outside `cargo make codegen`.
- **AR-AP-8**: Don't use `Isolate.run` for repeated work — send the work as a command on the existing worker bus.
- **AR-AP-9** — *amended by [ADR-0001](../../docs/adr/0001-ffi-data-transport-flatbuffers.md)*: Don't put JSON on the FFI wire or invent alternative envelope shapes; faillible functions return the FlatBuffers `Envelope`.
- **AR-AP-10**: Don't add per-call locking (`Arc<Mutex<T>>`, `RwLock`) around handles.

#### Important Gaps (resolve during Epic A/C)

- **AR-G-1 (NFR-P-1 sub-budget allocation)**: The < 2s repo-open target needs explicit numeric breakdown per sub-component (jj-lib open, lane-cache, op-log, bootstrap). Define in Epic A or B first story.
- **AR-G-2 (Diagnostics)** — *amended by [ADR-0001](../../docs/adr/0001-ffi-data-transport-flatbuffers.md)*: the FFI diagnostics function returns a FlatBuffers `Envelope` (NFR-S-2). WIP: the shape is small; no dedicated schema beyond the shared `.fbs`.
- **AR-G-4 (Schema inventory expansion)** — *amended by [ADR-0001](../../docs/adr/0001-ffi-data-transport-flatbuffers.md)*: `.fbs` schemas for `bookmarks`, `remotes`, `revset`, `settings`, `diagnostics`, `watchman_state` — added PR-style like `rust-error-codes.md`.
- **AR-G-5 (Watcher init ordering)**: Watcher must start before `zanshin_repo_open` returns.
- **AR-G-6 (Release-process doc)**: `docs/release-process.md` must document Sparkle EdDSA private-key handling in CI + local sign-tests.
- **AR-G-7 (MCP LLM-quality gate enforcement)**: Add `mcp-tester` smoke run as Epic G acceptance criterion.

#### Project Structure Anchors

- Cargo workspace at repo root; Flutter package at `app/`.
- `crates/{zanshin-jj, zanshin-diff, zanshin-graph, zanshin-ffi, zanshin-mcp, xtask}/`.
- `schemas/*.fbs`, `test-fixtures/repos/*.tar.zst`, `docs/{rust-error-codes,ffi-abi,release-process,watchman-setup}.md`.
- CI workflows: `.github/workflows/{ci.yml, release.yml, reproducibility.yml}`.
- Macros / tool configs at repo root: `Cargo.toml`, `rust-toolchain.toml`, `rustfmt.toml`, `cbindgen.toml`, `deny.toml`, `Makefile.toml`, `.cargo/config.toml`.

### UX Design Requirements

> Not applicable. Per PRD §3.2 and `feedback_scaffolding_scope`, Flutter UI is explicitly OUT OF SCOPE. No UX design document exists. The Dart-side bootstrap (worker isolate, FFI handle management, command bus) is the only Dart-side scope and is captured under FR-FFI / AR-AD-4 / AR-P-3.
>
> *Exception 2026-09-26 (Ralph): Epic 10, the commit-graph view, is built by Claude at Ralph's request; the rest of the Flutter UI stays Ralph's.*
>
> *Changed 2026-10-14 (Ralph): the rest of the Flutter UI is built by Claude too — Epic 11, the floating app shell; Ralph accompanies and reviews (Story 11.0). There is still no UX document: the UI's design input is the floating-client export and the design-system export (Epic 10 header, "Design update 2026-10-14").*

### FR Coverage Map

> Every FR from §"Functional Requirements" mapped to its primary epic. Cross-cutting NFRs and AR-* items are addressed in the epic descriptions below.

| FR | Epic | Notes |
|---|---|---|
| FR-JJ-1 | 2 | `zanshin_repo_open` |
| FR-JJ-2 | 2 | `zanshin_repo_init` |
| FR-JJ-3 | 2 | `zanshin_repo_clone` |
| FR-JJ-4 | 2 | working-copy status |
| FR-JJ-5 | 2 | revset resolution |
| FR-JJ-6 | 2 | change metadata read |
| FR-JJ-7 | 2 | op-log read |
| FR-JJ-8 | 2 | bookmarks list (read) |
| FR-JJ-9 | 2 | remotes list (read) |
| FR-JJ-10a | 6 | essentials: describe/new/edit/abandon (P0) |
| FR-JJ-10b | 6 | advanced: split/squash/rebase (P1 — story marked deferred 0.2) |
| FR-JJ-10c | 6 | rare: duplicate/restore/backout (P2 — story marked deferred) |
| FR-JJ-11 | 6 | bookmark CRUD (P1 — story marked deferred 0.2) |
| FR-JJ-12 | 6 | conflict ops + jj resolve |
| FR-JJ-13 | 6 | git fetch/push with progress (mutating) |
| FR-JJ-13c | 9 | remote-change poll: `git ls-remote` diff vs view, read-only, no op-log (Story 9.24, P1) |
| FR-JJ-14a | 6 | op-log undo (P0) |
| FR-JJ-14b | 6 | op restore + op-diff (P2 — story marked deferred) |
| FR-JJ-15 | 6 | settings read/write (P1) |
| FR-JJ-16 | 2 | Adapter-stability invariant established with read path |
| FR-DF-1 | 5 | line hunks → word-level via imara-diff |
| FR-DF-2 | 5 | tree-sitter-highlight syntax classes |
| FR-DF-3 | 5 | structured output, FlatBuffers (ADR-0001) |
| FR-DF-4 | 5 | diff between any two revisions |
| FR-DF-5 | 5 | bundled tree-sitter Kern-Set-9 grammars |
| FR-GR-1 | 4 | lane-assignment algorithm on jj-lib default_index — amended 2026-09-26: the design's layered layout in Dart (4.11); 2026-09-28: commit stacks with fixed columns (4.13) |
| FR-GR-2 | 4 | FlatBuffers output (lane, edges_below, color_idx) — ADR-0001; amended 2026-09-26: topology vectors + CSR (4.10, 4.12) |
| FR-GR-3 | 4 | full lane-cache on open + op_heads change |
| FR-GR-4 | 4 | render-slice API O(slice-size) — amended 2026-09-26: whole-revset topology + lazy content (4.10–4.12) |
| FR-GR-5 | 4 | 10k-commit lane-cache < 1s — amended 2026-09-26: topology call + Dart layout (4.10, 4.11) |
| FR-GR-6 | 4 | checkpoint-caching (P2 — story marked deferred post-0.1) |
| FR-FFI-1 | 1, 3 | cdylib skeleton + re-export wiring (1); substance (3) |
| FR-FFI-2 | 3 | opaque handle types |
| FR-FFI-3 | 3 | FlatBuffers boundary types (ADR-0001) |
| FR-FFI-4 | 3 | NativeCallable.listener for async signals |
| FR-FFI-5 | 3 | notify-rs watcher subsystem |
| FR-FFI-6 | 3 | watcher event latency < 100ms |
| FR-FFI-7 | 3 | Watchman-availability check API |
| FR-FFI-8 | 3 | progress callback contract |
| FR-FFI-9 | 3 | error model, no panic crossings |
| FR-FFI-10 | 3 | zanshin_ffi_version() handshake |
| FR-MCP-1 | 7 | rmcp-based standalone binary |
| FR-MCP-2 | 7 | stdio transport |
| FR-MCP-3 | 7 | read tools |
| FR-MCP-4 | 7 | write tools |
| FR-MCP-5 | 7 | LLM-quality tool descriptions (quality gate) |
| FR-MCP-6 | 7 | resources surface (P1 — story marked deferred 0.2 per OD-10) |
| FR-MCP-7 | 7 | bundled inside Zanshin.app |
| FR-MCP-8 | 7 | standalone CLI usability |
| FR-MCP-9 | 7 | same-repo concurrency (filesystem path) |
| FR-BO-1 | 1 | `cargo make build` produces signed/notarized `.app` (notarize step lit up in Epic 8) |
| FR-BO-2 | 1 | `cargo make test` runs full gate |
| FR-BO-3 | 8 | `cargo make sign` / `cargo make notarize` |
| FR-BO-4 | 8 | `cargo make release` orchestration |
| FR-BO-5 | 1 | Dart Hooks integration |
| FR-BO-6 | 1 | generated code committed; explicit codegen target |
| FR-BO-7 | 1 | toolchain pinned |
| FR-BO-8 | 8 | reproducibility CI (two-build diff) |
| FR-DR-1 | 8 | Apple Developer ID codesigning |
| FR-DR-2 | 8 | notarization via notarytool |
| FR-DR-3 | 8 | Sparkle appcast |
| FR-DR-4 | 8 | update check privacy |
| FR-DR-5 | 8 | GitHub Releases automation |
| FR-DR-6 | 8 | Homebrew Cask (P2 — story marked deferred post-0.1 per OD-5) |
| FR-RX-1 | 3 | op_heads → callback < 100ms |
| FR-RX-2 | 3 | external-edit end-to-end < 500ms |
| FR-RX-3 | 7 | MCP-mutation routing validated through MCP epic |
| FR-RX-4 | 3 | watcher recovery from FS disturbances |

**Coverage check:** all 67 FRs mapped. Eight items are explicitly marked as deferred-story (P1/P2) within their natural epic — they remain in scope as story stubs but are released after 0.1.

## Epic List

> **Sequencing:** Epic 1 → Epic 2 → Epic 3, then Epics 4, 5, 6 parallelizable, then Epic 7, then Epic 8. Epic 3 (FFI Keystone) blocks all downstream epics that need the FFI envelope/handle/watcher patterns.

### Epic 8: Build Output (WIP)

**Goal:** Produce an unsigned, unnotarized `.app` for local development as the WIP build output. The full release pipeline (codesigning, notarization, Sparkle auto-update, GitHub Releases automation, reproducibility CI, Homebrew Cask) is **deferred to the release phase** — see PRD § 4.7.

**User outcome:** `cargo make build` from a fresh clone produces `app/build/macos/Build/Products/Release/Zanshin.app` (unsigned, unnotarized, dev mode) that opens a test repo, exercises the FFI surface, and fires the watcher callback. No release pipeline, no distribution channel, no auto-update.

**FRs covered (WIP):** FR-BO-1 reduced to "unsigned `.app`".

**Deferred to release phase:** FR-BO-3 (sign/notarize targets), FR-BO-4 (release orchestration), FR-BO-8 (reproducibility), FR-DR-1 (codesigning), FR-DR-2 (notarization), FR-DR-3 (Sparkle appcast), FR-DR-4 (update-check privacy), FR-DR-5 (GitHub Releases automation), FR-DR-6 (Homebrew Cask). Plus: AR-G-6 (`docs/release-process.md`), NFR-PRIV-3, NFR-DU-1..4, NFR-B-4.

**NFRs in WIP:** None.

**WIP-rework:** Original Epic 8 (11 stories: codesign infra, sign/notarize targets, notarytool integration, Sparkle EdDSA appcast, GitHub Pages hosting, update-check privacy, release orchestration, GitHub Releases automation, reproducibility CI, release-process.md, Homebrew Cask) collapsed into one story (8.1) for the unsigned build. All 11 originals deleted.

**Sequencing:** Concurrent with Epic 1 (just the build-target definition). No downstream blocking.

---

### Cross-Cutting Concerns (no dedicated epic)

These are reviewed in every epic's acceptance criteria rather than implemented once:

- **NFR-R-1, NFR-R-2** — no data loss, every mutation visible/reversible in op log. Review gate in Epics 2, 6, 7.
- **NFR-PRIV-1, NFR-PRIV-2, NFR-PRIV-4** — no telemetry, no third-party analytics SDKs. Code-review gate in every epic.
- **NFR-ST-1, NFR-ST-2** — FFI-contract stability. Inactive in WIP (0.x); breaking changes allowed. Review gate when release-phase begins.
- **AR-P-2** (snake_case JSON), **AR-P-7** (test layout), **AR-AP-3..AP-10** — enforced by tool configs and lint/CI gates set up in Epic 1; passive thereafter.

> **Sequencing recap (WIP):** Epic 1 → Epic 2 → Epic 3, then Epics 4, 5, 6 parallelizable, then Epic 7. Epic 8 is concurrent with Epic 1 (just the unsigned build target). Epic 3 (FFI Keystone) blocks all downstream epics that need the FFI envelope/handle/watcher patterns. Epic 9 (the ADR-0003 operation build-out) follows Epic 6 and is post-WIP-minimal (scheduling TBD). **2026-09-26:** Epic 4 is reopened for Stories 4.10–4.12 (topology/content split, the Dart layout engine on the worker isolate, the topology wire); Epic 10 (the commit-graph view — Flutter UI built by Claude at Ralph's request) runs 10.1–10.4 on fake data and adopts 4.10–4.12 in 10.11 / 10.12. **2026-09-28:** the design update adds Story 4.13 (commit stacks in the engine) and Story 10.17 (commit stacks in the view). **2026-09-30:** the gaps study and the animation showcase add Stories 10.19 (hidden history) and 10.20 (graph animations). **2026-10-14:** the floating-client export and the design system add Stories 4.14, 4.15, 9.48–9.50 and 10.21–10.27, and Epic 11, the floating app shell, which Claude builds after Ralph's scope change.
> **2026-10-16:** the design-system rounds 1–3 add Stories 11.11 (the Zs control library and the Widgetbook catalogue), 11.12 (the window foundation) and 11.13 (the menu bar and shortcuts); the decisions 16.1–16.47 are in the Epic 11 header.
> **2026-10-17:** Story 11.14 (the `zanshin_ui` package: tokens, materials, DS icons and later the controls leave `app/`) comes before 11.11.
> **2026-11-07:** the Dart architecture review adds Stories 11.24 and 11.25 (the DI graph as the app's one composition root, a linear boot); 11.24 comes first.

---

## Epic 8: Build Output (WIP)

> **WIP-rework (2026-05-17):** The original Epic 8 (11 stories: codesign infra, sign/notarize targets, notarytool, Sparkle EdDSA appcast, GitHub Pages hosting, update-check privacy, release orchestration, GitHub Releases automation, reproducibility CI, release-process.md, Homebrew Cask) is **collapsed to a single Story 8.1**. The full release pipeline is deferred to the release phase. PRD § 4.7 deferred-box is authoritative.

Produce an unsigned, unnotarized `.app` for local development as the WIP build output. No codesign, no notarization, no Sparkle, no GitHub Releases, no reproducibility CI.

### Story 8.1: Produce an unsigned `Zanshin.app` for local development

As a developer iterating on Zanshin locally,
I want `cargo make build` to produce an unsigned, unnotarized `.app` bundle that opens a test repo, exercises the FFI surface, and fires the watcher callback,
So that the WIP scaffold is observable as a working macOS application without any release-grade overhead.

**Acceptance Criteria:**

**Given** the workspace from Epic 1 + the artefacts from Epics 2–7
**When** `cargo make build` is invoked from a clean checkout
**Then** the build succeeds end-to-end (Rust workspace + Dart Hooks + Flutter macOS build)
**And** the output is `app/build/macos/Build/Products/Release/Zanshin.app` (unsigned, unnotarized)
**And** the build does NOT shell out to `codesign`, `notarytool`, or any signing/notarization tooling.

**Given** the unsigned `.app`
**When** double-clicked on a developer's macOS machine
**Then** macOS Gatekeeper warns the user (expected — unsigned app)
**And** with `xattr -d com.apple.quarantine` (or right-click → Open) the app launches.

**Given** the running app
**When** it opens a known test fixture repo
**Then** the FFI surface (read path) returns valid JSON
**And** the watcher fires at least one Dart callback when the repo's `op_heads/heads/` is mutated
**And** the diagnostics API returns the WIP-minimal `{ app_version, git_sha, log_path }` payload.

**Given** the Makefile.toml `build` target
**When** inspected
**Then** it documents (via comments) that the `sign`, `notarize`, `release` targets are deferred — pointer to PRD § 4.7
**And** stub targets (`cargo make sign`, `cargo make notarize`, `cargo make release`) either are absent or print a "deferred — see PRD § 4.7" message and exit non-zero.

**Edge case — Hardened-runtime entitlements:**

**Given** the unsigned `.app` still has `Info.plist` entitlements declared (placeholder values from Story 1.2)
**When** launched in WIP
**Then** the placeholder entitlements do not block local execution
**And** real entitlement values are populated when codesigning lands in the release phase.

**Edge case — `flutter run` parity:**

**Given** Ralph also uses `flutter run -d macos` for UI iteration
**When** that command runs (after `cargo make build` has produced the cdylib)
**Then** the running app behaves identically to the bundled `.app`
**And** both paths consume the same `bindings.dart` + `zanshin_ffi.dylib`.

---

## Epic 14: Findings of the code review of 2026-11-30

> **Granularity:** backlog-level, like Epics 9–13. Full acceptance criteria are written per story (via `bmad-create-story`) when it is scheduled.
>
> **Tags:** `[fix]`: the story changes behaviour. `[refactor]`: the story moves code and changes no behaviour. `[docs]`: documents and comments only. `[test]`: tests, test helpers and test tooling only. `[UI]`: the change touches widgets, so the story checks the touched windows in the running catalogue or app.
>
> **Added 2026-11-30 (Claude, at Ralph's request for a code review; the stories are not yet reviewed by Ralph, the decisions below are his).** Source: `_bmad-output/planning-artifacts/research/technical-code-review-2026-11-30.md`. The finding ids below (A1, G2, J1, …) are the report's.

**What the findings rest on.** Eight reviewers read the code. A second pass of five (report §9; findings N1–N9) and a third of seven (report §10; findings D1–D43) read what the first left out, except the tests. A pilot of four reviewers then read 444 tests of the UI and the 511 scenarios of the parity oracle, about 21,000 of 204,000 test lines (report §11; findings T1–T25). Three more then read the tests of the inspector, of graph actions with drag and toasts, and of the rail panels with Projects: about 640 tests in 20,000 lines (report §12; findings T26–T56, and P1–P11 for what they noticed in the product). Nothing was built or run, and no finding was reproduced. The report marks each finding as read by Claude, read in part, or reported by a reviewer only. A `[fix]` story therefore starts by reproducing each finding it owns, in a test where possible. A finding that does not reproduce gets no fix; it is closed in the ledger with the reason.

**Decisions (Ralph, 2026-11-30).**
- **14.a** Copying several diff lines keeps the line breaks. In side by side only the side the selection started on is copied.
- **14.b** One sweep: story and epic references (3,316 comment lines) leave the comments, the schema and the ARB descriptions, and the 555 comment lines that cite jj v0.46.0 get the pinned tag.
- **14.c** The graph shows a failed watcher with its stale notice, for now. Before it is built, Ralph sees in the design how the graph shows it, with the failure simulated: the real error will probably never occur, so a simulation is the only way to see it.
- **14.d** Closing Projects during a clone asks. The sheet also offers to close the window by itself once the clone is done.
- **14.e** Both steps: after the handle-scoped worker methods are folded into `RepoHandle`, one table-driven `HandleRequestCommand` replaces the per-verb command classes. The rule on the sealed `WorkerCommand` hierarchy changes with it.
- **14.f** The naming rule changes to "the jj command path, verbatim". No export is renamed.
- **14.g** `crates/zanshin-jj/src/cancel.rs` becomes an allowed place for `unsafe`. `Isolate.run` in the minimap and the router gets no exception yet: first a benchmark of `Isolate.run` against a long-lived helper isolate, if one can be built (14.14).

**Decisions (Ralph, 2026-12-01), after the review of the tests.**
- **14.h** The menu of an immutable card reads "Immutable · ‹reason›", as Story 10.15 and the design system say (T2).
- **14.i** The conflict glyph of file and folder rows and the Conflict flag in the inspector's header use the `conflict` token, as the design system does (T37).
- **14.j** jj's rule stays: a name that is a tag and a bookmark means the tag. Settings and the bookmark row show a hint when a tag has the bookmark's name (D31, N5).
- **14.k** Mutation testing of the Rust code is measured once, and built so that it can be run again when needed: a `cargo make` task like the ones the repo has, no throwaway code (14.23).
- **14.l** A bookmark on a divergent change behaves as a jj CLI user expects: the row acts on the commit the bookmark points at, as `jj new <bookmark>` does (P11). Story 10.14 (f) said "the first of its commits in the layout"; that was Claude's proposal.
- **14.m** The splash stays for at least 1 s, as the spec says; the code has 3 s.
- **14.n** Whether an Allow in the push sheet can be taken back is decided when 14.18 is scheduled. Claude first shows Ralph in the design what the case is; he has not met it.
- **14.o** A verb that changes nothing shows the CLI's wording for that verb, for example "No bookmarks to update." for `jj bookmark move`.

**House rules for this epic.**
- **Reproduce first** (above).
- **The witness runs at the level of the defect.** The pilot on the tests looked at 26 known defects: 13 had no test, and 9 passed a test that ran against a stand-in or checked something next to the defect (report §11.6). A witness for a defect in a widget taps or types into the control in a widget test and reads the control. A witness for what jj reads, writes or refuses runs against a real worker or the oracle. A stand-in the witness leans on gets the real thing's rule in the same story (report §11.3); the stories below name theirs. Once 14.24 has landed, it also gets a case in the conformance test there. Since 2026-12-01 the rule also stands in `project-context.md` (Testing Rules), and `/story-loop` sends it with every story run.
- **CLI parity is decided.** A finding whose fix is to match the CLI's observable behaviour (J1–J3, J5–J9) needs no decision from Ralph: fix it. Each gets a scenario in the parity oracle (`crates/zanshin-parity/tests/oracle/scenarios.rs`) where the oracle can see it.
- **Measure before optimising.** No performance finding of the report was measured. 14.14 measures first and drops what does not show.
- **`[refactor]` stories change no behaviour**, as in Epics 12 and 13. Existing tests change only where a symbol is renamed or a file moves.
- **The gate** is the definition of done for every story, as always.

**Sequencing.** 14.1–14.8 and 14.17–14.21 are fixes and independent of each other; 14.3 first, because it holds the one finding rated high, then 14.18 and 14.20, whose findings block everyday paths (pushing a change without a description, saving a name with a bracket). 14.9 before 14.10 and 14.11 (the edition changes the code they move). 14.13 after 14.4, 14.5 and 14.17–14.19, so the fixes land in the files before they are split. 14.14's benchmark before 14.16 writes the `Isolate.run` rule (decision 14.g); the rest of 14.16 can run at any time. 14.21 before the 14.1 and 14.2 scenarios, so they are written with an expected outcome. 14.22 after 14.3, 14.4, 14.5 and 14.17–14.20, so it does not rewrite a test a fix is about to change. 14.23 before 14.10 and 14.11: their refactorings lean on the Rust tests, so it helps to know first what those tests miss. 14.24 after 14.3, 14.18 and 14.20, whose stand-ins it checks first, and before 14.4, 14.5, 14.17 and 14.19, which use its fixture repository.

---

### Story 14.1: jj read side behaves like the CLI [fix]
*(Added 2026-11-30, Claude — code review.)*

**Motivation.** Five places where `zanshin-jj` keeps its own copy of something the CLI builds once, and the copies drifted (report §2.4).

**Scope.**
1. J1: `immutable_heads_expression` returns the heads with `root()`, as `parse_immutable_heads_expression` does (`frontend/src/revset_util.rs:57-58` @ v0.47.1); `git push` with `immutable_heads() = "none()"` on a remote without known refs then pushes. `immutable_expression` then only adds `.ancestors()` and builds the same set as today. The doc comment at `revset.rs:1176-1178` is corrected with it.
2. J2: revset parsing uses the loaded `[fileset-aliases]`. One function builds the `RevsetParseContext` for `revset.rs` and `template.rs`.
3. J8: `working_copy_status` reads copy records from every parent of `@`.
4. J9: the builtin layer no longer sets `revsets.log`; jj-cli's default `builtin_log()` applies.
5. J4: `diff_lines` reads with no inline-alternation limit, so a requested line keeps both numbers.

**Non-goals.** The write verbs (14.2). Splitting `config.rs` (14.11).

**Depends on.** Nothing.

**Witnesses.**
- A test or oracle scenario per item that fails before the change.
- `cargo make test` is green.

**Related:** 14.2, 14.11.

---

### Story 14.2: jj write verbs behave like the CLI [fix]
*(Added 2026-11-30, Claude — code review.)*

**Motivation.** Four small differences from `jj` in the write path; none changes repository data (report §2.4).

**Scope.**
1. J3: `abandon` builds its targets from the evaluated revset, so the op description and `abandoned_change_ids` follow the CLI's order and hold no duplicate.
2. J6: `git remote add` / `remove` / `rename` write `RemoteName::as_symbol()` into the op description.
3. J7: `resolve` checks in the v0.47.1 order (not normal files, executable bit, then sides).
4. J5: `bookmark_create`, `bookmark_delete`, `file_track`, `file_untrack` and `abandon(&[])` refuse a missing argument before the pre-verb snapshot (`with_checked_verb`).

**Non-goals.** Refactoring the verb wrappers beyond item 4 (14.11).

**Depends on.** Nothing.

**Witnesses.**
- An oracle scenario for a multi-target abandon in ancestor-first order, and for a remote name that needs quoting.
- A test that an empty argument writes no operation on a dirty working copy.

**Related:** 14.1.

---

### Story 14.3: Closing a project, cloning and the menu do not wait on the network or act on the wrong window [fix] [UI]
*(Added 2026-11-30, Claude — code review.)*

**Motivation.** Closing or switching a project waits for the old repository's fetch, poll or push, and nothing cancels it (A1, rated high). The same queues cause A2. A3–A7 are smaller faults in the same files (report §2.1).

**Scope.**
1. A1: `SyncModel` keeps the `cancel` of its fetch, poll and push and calls it in `dispose()`; the session closes the old handle without holding its serial queue.
2. A2: a clone runs outside the session queue. Closing Projects while a clone or creation runs asks (decision 14.d): cancel the clone, keep the window open, or close the window by itself once the clone is done.
3. A3: the zone handler in `main.dart` logs through the logging façade.
4. A4: the Change, Go and graph View items are enabled only while the project window is key.
5. A5: `PushSheetModel.push` leaves `pushing` on any error. A6: the "Opened" toast goes when the session's repository changes. A7: the push sheet's Fetch fix-it goes through `SyncModel.fetch()`.
6. D22: the last-opened label counts calendar days once past 24 hours, so "1d ago" is never older than "yesterday". D23: the labels in an idle Projects window follow a minute tick while the window is active.

**Non-goals.** Splitting `projects_tree.dart`, `projects_window.dart` or `push_sheet.dart` (14.13).

**Depends on.** Nothing.

**Witnesses.**
- A test with a fetch that never ends: closing the project returns, and the fetch is cancelled. `FakeRemoteSync.cancel` records its call and ends the held call as cancelled; today it is empty (T8).
- A5: an error that is not an FFI error, thrown by the stand-in's push.
- A1, A6: `FakeProjectRepo.close()` can be held, and `read` and `trackBookmarks` fail after it, as a closed handle does (T39). `home_page_test.dart:521-538` expects Track to run on the old repository after a switch (T30); it changes with A6.
- A4: the menu test's rig makes the main window key, and one test with Projects key expects the Change items off; today the rig has no key window (T31).
- D22: `relative_time_test.dart:21-22` expects "yesterday" at 30 hours and "1d ago" at 39 (T29); it changes. D23: the Projects window takes its clock from outside, so a test can set it (T43).
- Marionette: close and switch a project during a fetch; ⌘⌫ in Projects changes nothing in the graph.

**Related:** 14.7 (the worker side of close).

---

### Story 14.4: Graph — scroll, drag and reload do not cross [fix] [UI]
*(Added 2026-11-30, Claude — code review.)*

**Motivation.** Six findings where scroll, drag and reload reactions meet in `_CanvasController` and `GraphViewModel` (report §2.2). G2 can run a verb on the wrong change.

**Scope.**
1. G2: the drop target is resolved again when the canvas scrolls during a drag. Reproduce first: it is read from the code only.
2. G3: a layout request in flight when a drag starts does not land during the drag; the reload runs after it.
3. G1: a far "Go to" jump notifies the minimap and the overlay layers.
4. G4 (decision 14.c): the graph shows a failed watcher with its stale notice and clears `degraded` on the next good event. First the design: Ralph sees how the graph shows it before anything is built. The failure is simulated, in the design and in a catalogue use case, because the real error will probably never occur.
5. G5: abandon clears the selection only when the selected change was abandoned.
6. G6: the drag ghost's `OverlayEntry` is disposed.
7. P7 (a reviewer's report; reproduce first): an operation event clears the drop preview of the current target too, as Story 10.10 item 4 asks; today the cache is cleared on the next target change (`graph_drag.dart:261-297`).

**Non-goals.** Splitting the two controllers (14.13).

**Depends on.** Ralph's go on the design, for item 4 only.

**Witnesses.**
- A test per item; for G3 a load that completes while `drag.holding`. The scripted source holds the layout request across `drag.start`; no drag test does that today (T47).
- G2: `graph_drag_test.dart:1210-1260` scrolls under a resting pointer in its setup and needs the menu on the old target (T38); it changes with the fix.
- G5: the witness abandons a change that is not selected; `graph_view_model_test.dart:715-724` abandons the selected one (T34). Story 10.9's "abandon: nothing is selected" gets a dated note.
- Marionette: a far jump moves the minimap band with the canvas.

**Related:** 14.13.

---

### Story 14.5: Inspector — what is shown is what is sent [fix] [UI]
*(Added 2026-11-30, Claude — code review.)*

**Motivation.** Nine findings in the inspector, the diff and the search (report §2.3), and one of the second pass (N3, report §9.2). Most come from state kept twice: text controllers and model drafts.

**Scope.**
1. I1 (decision 14.a): copying several diff lines keeps the line breaks; in side by side only the side the selection started on is copied. The two tests that pin the joined text change with it.
2. I2: the composer stays blocked until an entry newer than the finished action has loaded.
3. I3: one source for the composer and describe text.
4. I7: a whole-file pick is sent as an exact-file fileset (`root-file:`), not as a prefix.
5. I4, I6: the squash plan read gets the serial and operation guard the other reads have. I5: the Viewed toggle is off while another file's diff is shown. I8: `opened` is cleared with `gaps`. I9: `/` does not fire on `?`.
6. N3: in side by side, the line menu on the left half of a line opened from an unchanged gap carries that line's number. `_SideCell` finds its source among the rows shown, not only in `hunk.lines`.
7. T13 (a reviewer's report; reproduce first): a gap read that returns fewer lines than asked, or none, does not leave an opened gap without lines. The test's gap read can return fewer lines, as the real read does at the end of a file.
8. P1: the describe form's footer and its Save tooltip show the command with the short id, as the squash form in the same footer does (decision 16.35). Today they are built from the full key (`graph_inspector.dart:3197-3198`), and the test expects that (`graph_inspector_test.dart:1717`, `:1720`; T36).
9. Two reports of a reviewer on I2 and I3; they guide "reproduce first" (P5, P6). I2: commit then commit did not show in the code; after a split on `@` the button reads "Commit all" and is enabled until the new layout lands. I3: describing `@` through its title leaves the composer's fields on the old text, and a describe form that stays open over a reload keeps its old prefill, so Save writes it over the newer description.
10. T37 (decision 14.i): the conflict glyph of a file or folder row and the Conflict flag in the inspector's header use `colors.conflict`, as the design system's card does (`content.css:31`); today they use `colors.warn` (`inspector_file_row.dart:197`, `inspector_folder_row.dart:149`, `graph_inspector.dart:2767`). The tests that expect `warn` change (`graph_inspector_test.dart:4853`, `:4884`), and Story 10.51 item 4 gets a dated note.
11. The stand-ins of the inspector tests (T44, T45): after a commit or split the action stand-in reports the new working copy and the layout changes, both count operations with one counter, and the squash plan can be held and writes its snapshot operation.

**Non-goals.** Splitting `graph_inspector.dart` (14.13). The non-lazy diff body (in the ledger).

**Depends on.** Nothing.

**Witnesses.**
- A test per item; for I7 a change that deletes `foo` and adds `foo/a.txt`.
- I1: the two tests that expect the joined text (`inspector_diff_view_test.dart:2739-2757`, `:2885`; T1) expect the line breaks and one side.
- I7: the tests that expect `root:<path>` change in `graph_inspector_test.dart`, `graph_actions_test.dart`, `graph_drag_test.dart` and `graph_toasts_test.dart` (T32). The form comes from Story 10.48's witnesses; they get a dated note.
- I4: "a new operation closes the squash form" (`graph_inspector_test.dart:5014-5028`; T33) changes with the narrower rule.
- N3: side by side, a secondary tap on the left half of a line opened from a gap. Today's tests right-click lines of a hunk only (`graph_inspector_test.dart:6391-6448`).
- Marionette: copy from a unified and a side-by-side diff and compare the clipboard.

**Related:** 14.13.

---

### Story 14.6: Zs controls and the window chrome — keyboard, focus and hover [fix] [UI]
*(Added 2026-11-30, Claude — code review.)*

**Motivation.** Six findings in `packages/zanshin_ui` and the runner (report §2.6), and four of the second pass (N6–N9, report §9.2).

**Scope.**
1. U1: a keyboard move of the highlight scrolls it into view, in `ZsMenuPanel` and `ZsSelect`.
2. U2: an open menu or select list closes when its window stops being key.
3. U3: typeahead ignores a key pressed with ⌘, ⌃ or ⌥. Check first that Flutter reports a character with ⌘ held.
4. U4: hover follows disable and enable; the "disabled with a reason" wrapper keeps one tree shape.
5. U5: the tabs variant of `ZsSegmented` has the tab role; `_CoreSemantics` forwards `role`.
6. U6: `MainWindowChrome` undoes its full-screen changes when the entry fails, as `WindowChromeHost` does.
7. N6: the disabled large primary button keeps its glass blur. It fades through `ZsFade`, not through the `Opacity` of `ZsControlCore`. Reproduce first in the catalogue, over a busy backdrop.
8. N7: the resize-edge line stays after a drag is released while the pointer is on the edge.
9. N8: a chosen `ZsRadio` takes no hover from its row, and a radio's own hover does not depend on the highlight mode. N9: a split-button part shows `--text` on keyboard focus.

**Non-goals.** The token tables (14.15).

**Depends on.** Nothing.

**Witnesses.**
- Widget tests for U1, U3, U4, U5 and N7–N9.
- Marionette on the catalogue: a select with more rows than fit the window; the disabled large primary beside the enabled one.

**Related:** 14.15.

---

### Story 14.7: Bridge and FFI — close order, guards and what the log says [fix]
*(Added 2026-11-30, Claude — code review.)*

**Motivation.** Eight low-severity findings in `packages/zanshin_core` and `crates/zanshin-ffi` (report §2.5), and five of the third pass (D1–D3, D5, D6, report §10.2). None is a known failure; several remove an assumption that only a comment holds.

**Scope.**
1. B1: `_doClose` clears the event sink before it kills the worker.
2. B2: every C-string adapter rejects an interior NUL on the calling side; the dispatch log names the error's type and leaves its text out.
3. B3: a compile-time check that `RepoSession` is `Send`; the SAFETY comments name the per-handle scheduler. `ZanshinBuf`'s `Send`/`Sync` impls go, or their comment is corrected.
4. B4: a panic hook logs location and message. B5: one FFI call shell enters a span inside `catch` (shared with 14.10).
5. B6: the watcher's rule and log text match the code, or the latest `OpHeadsChanged` is kept.
6. B7: the decoders materialise their lists. B8: `_lastPreconditions` and unattached cancel tokens are released.
7. D1: `diffLines` returns its lines with the call's warnings (`WarnedList<HunkLine>`), like every other handle verb; its one caller follows. D2: `abandon` rejects an interior NUL, with the other verbs of item 2 (the third-pass reports list them).
8. D3: a cancel remembered for a queued network call is forgotten when that call never starts. D6: `zanshin_git_push` and `zanshin_fix` release their cancel token when the request reader refuses; passing the token as a scalar argument, as `zanshin_git_remote_changes` does, is one way.
9. D5: an unknown `ResolveTool` is refused with `ffi.invalid_argument`, as the sibling readers do; the wrapper's error list names the case.

**Non-goals.** The request-reader and error-constructor helpers (14.10).

**Depends on.** Nothing.

**Witnesses.**
- A test per item where one can be written; B3 fails to compile when `RepoSession` holds an `Rc`.
- `cargo make test` is green, coverage included.

**Related:** 14.3, 14.10.

---

### Story 14.8: The gate sees the lint plugin, Swift and new advisories [fix]
*(Added 2026-11-30, Claude — code review.)*

**Motivation.** Four inputs the gate plan does not see (report §2.7).

**Scope.**
1. X1: the gate stamp holds the revision and dirty state of the `extra_lints` checkout, and `flutter --version`.
2. X2: a change under `packages/zanshin_shell_macos/macos/` plans `test-runner`.
3. X3: `test-cargo-deny` is planned when the last green run is older than a set number of days.
4. X4: a run with both removed and new coverage entries fails unless the removal is acknowledged; the extern-coverage guard requires a positive `FNDA` line.

**Non-goals.** New gate steps.

**Depends on.** Nothing.

**Witnesses.**
- A `gate_plan.rs` test per rule.
- After a commit in `../lints`, `cargo make test` plans the `*-analyze` steps.

**Related:** Story 13.11 (the plugin in the gate).

---

### Story 14.9: Rust edition 2024, and lints that check the `unsafe` and panic rules [refactor]
*(Added 2026-11-30, Claude — code review.)*

**Motivation.** The workspace is on edition 2021 with Rust 1.99.1, with no recorded reason. The rules "every `unsafe` block has a SAFETY comment" and "no `unwrap` / `expect` in code reachable from FFI" are checked by review only (report §5).

**Scope.**
1. `edition = "2024"` and `resolver = "3"` in `Cargo.toml`; `rustfmt.toml` follows and its comment names the current toolchain. `cargo fix --edition`, then the diff by hand.
2. `[workspace.lints]`: `unsafe_op_in_unsafe_fn`, `clippy::undocumented_unsafe_blocks`. For `zanshin-jj` and `zanshin-ffi` also `clippy::unwrap_used` and `clippy::expect_used` outside tests, if the findings are few; report the count before fixing.
3. `#[allow]` with a WHY becomes `#[expect(…, reason = "…")]`; `crates/zanshin-ffi/src/op_log.rs:753` gets its reason.
4. `crates/zanshin-jj/src/copy_cache.rs`: no `expect`, and the SPDX line. The SPDX line also for `AppDelegate.swift` and `RunnerTests.swift`; `.editorconfig` says MIT.

**Non-goals.** Rewriting nested `if let` into let chains everywhere: only where a file is touched anyway.

**Depends on.** Nothing. `crates/zanshin-jj/src/cancel.rs` is an allowed place for `unsafe` (decision 14.g); its blocks keep their SAFETY comments.

**Witnesses.**
- `cargo make test-full` is green; `coverage-baseline.txt` does not drop.
- The regenerated FFI header and bindings are part of the change if `cbindgen` output moves.

**Related:** 14.10, 14.11.

---

### Story 14.10: `zanshin-ffi` — one call shell, one request reader, smaller files [refactor]
*(Added 2026-11-30, Claude — code review.)*

**Motivation.** Three five-line patterns repeat 73 to 115 times, and `envelope.rs` and `repo.rs` hold several jobs each (report §3).

**Scope.**
1. One call shell (`debug!`, `catch`, token) for the wrappers; one closure-taking request reader; `FfiErrorObj::new(code, context)`; the string and id vector helpers in one module. The reader replaces `root` in `metaedit_duplicate_fix.rs:46-54` (D4), a safe function that returns a table with a caller-chosen lifetime: the new one keeps the borrow inside the closure. The `strings` helpers carry two contracts under one name (absent is empty; absent is `None`), so the merged module needs two names.
2. `envelope.rs`: the code constants to `codes.rs`, the noun builders to their noun files. `repo.rs`: session, verbs and fetch apart.
3. Remove `handle::validate_handle`, `vec_into_ffi_buf` and `zanshin_buffer_free` with their test and allow-list entry, after checking that nothing calls them.
4. The common error ladder is described once in `docs/ffi-abi.md`; the wrappers' doc comments refer to it.

**Non-goals.** Renaming exports: decision 14.f keeps the names and changes the rule. `pub(crate)` for the whole crate.

**Depends on.** 14.9.

**Witnesses.**
- No behaviour change: the FFI tests pass unchanged.
- `zanshin_ffi.h` and `bindings.dart` are regenerated and committed.

**Related:** 14.7.

---

### Story 14.11: `zanshin-jj` — `repo.rs` and `config.rs` split, shared helpers [refactor]
*(Added 2026-11-30, Claude — code review.)*

**Motivation.** `repo.rs` has 6,023 lines and `config.rs` 5,089; the same error mappers and verb tails exist in up to eight modules (report §3).

**Scope.**
1. `repo.rs`: the `impl Repo` blocks into files per verb family. `config.rs`: stack loading, typed getters, repo-config writers.
2. One home for the error mappers (`be`, `jj`, `res`, `rev`), for `finish_tree_rewrite`, for the finish used with a `CommandEnv`, and for the saturating `usize` to `u32` conversion.
3. `with_checked_verb` is the only place for argument checks.
4. The nine owned `ChangeId` parameters become borrows and their `#[allow]` goes.

**Non-goals.** Merging the tag and bookmark tracking code: upstream duplicates it too, and mirrored code eases a pin bump.

**Depends on.** 14.9; 14.1 and 14.2, so the fixes land first.

**Witnesses.**
- No behaviour change: `tests/it` and the parity oracle pass unchanged.
- The per-file coverage of every new file is at or above the floor.

**Related:** 14.1, 14.2.

---

### Story 14.12: `zanshin_core` — a verb is written in fewer places [refactor]
*(Added 2026-11-30, Claude — code review.)*

**Motivation.** A verb is spelled in six places for about 100 verbs: adapter, command class, switch arm, handler, `ZanshinWorker.verb` and `RepoHandle.verb` (report §3).

**Scope.**
1. The handle-scoped `ZanshinWorker` methods move into `RepoHandle`; the tests that used them to reach `ffi.invalid_handle` use `send`.
2. `_lookUp` and `_withHandle` take a `HandleScopedCommand`, so a command that forgets the marker does not compile.
3. One `okPayload<T>` helper for the decoders' ok-and-payload guard (today 8 copies of `_okEnvelope`, 43 `if (!env.ok)` and 54 `payload is! fbs.X`). One rule for a field Rust always writes: the decoders either all refuse an absent value as `ffi.unknown` or all read it as empty; the rule goes into `project-context.md`.
4. `zanshin_core.dart` exports every type a public `RepoHandle` method returns.
5. Second step (decision 14.e), after items 1–4: the request bytes of a handle-scoped verb are built on the main isolate, and one `HandleRequestCommand` (handle id, request kind, bytes) replaces the per-verb command classes. The worker dispatches over a table keyed by the request-kind enum, so the `switch` stays exhaustive. The rule on the sealed `WorkerCommand` hierarchy in `project-context.md` is rewritten in the same change.

**Non-goals.** One-copy replies (14.14).

**Depends on.** Nothing.

**Witnesses.**
- No behaviour change: the package's tests pass with the same count.
- The line counts of `zanshin_worker.dart`, `worker_command.dart` and `repo_handle.dart` before, after items 1–4 and after item 5, in the story's notes.
- A request kind without a table entry does not compile.

**Related:** 14.14.

---

### Story 14.13: The app's largest files split; shared helpers in one place [refactor] [UI]
*(Added 2026-11-30, Claude — code review.)*

**Motivation.** `graph_inspector.dart` has 6,886 lines; eight more files in `app/lib` have more than 1,800. Small helpers exist up to six times (report §3).

**Scope.**
1. `graph_inspector.dart` into `part` files along the report's cut (view model, header, title, describe form, meta, chips, actions, changes, composer); `graphBlockedReason` and `graphShortId` into a small shared file.
2. `_CanvasController`: drop targeting with auto-scroll, and the peek and tooltip timers, into their own classes. `GraphViewModel`: the request queue and the action runner.
3. The widget-free diff model out of `inspector_diff_view.dart`.
4. `projects_tree.dart`, `projects_window.dart`, `push_sheet.dart`, `operation_changes_model.dart`, `graph_search_field.dart`, `graph_card_menu.dart`: controller, model and views apart.
5. One home each for: revset and shell quoting (in `zanshin_core`, with one rule), the `git` remote name, "is the focus in a text field", the jj error text, the serial queue.

**Non-goals.** Changing who owns selection and drag state (a later story, once the files are split).

**Depends on.** 14.4, 14.5, 14.17, 14.18, 14.19.

**Witnesses.**
- No behaviour change: `flutter test` in `app` passes with the same count.
- Marionette: the inspector, the graph and Projects behave as before.

**Related:** Stories 13.8–13.10.

---

### Story 14.14: Measure, then cut rebuilds, copies and discarded work [refactor] [UI]
*(Added 2026-11-30, Claude — code review.)*

**Motivation.** The report lists performance findings (§4); none was measured. Ralph asked on 2026-12-01 how to keep them from coming back without reading the code again: items 4–6 make the fixes checkable.

**Scope.**
1. Measure these on a large repository and keep the numbers in the story: a menu-bar rebuild per model notification; an inspector rebuild per content page; a diff hover; a change of the pinned cards; a window resize (`ZsRoot` builds a `ThemeData` per build); the worker calls per jj operation; the copies per reply. From the second pass (report §9.4): the edge paths rebuilt on every paint; the gap placer on a long dashed edge; the router's detour phase on a merge-heavy recording; `ZsMetrics.of` resolving on every call. From the third pass (report §10.7): tree-id lists that may carry their whole reply buffer back to the worker; the rail panels and the operation view rebuilding on every graph notify; `_menuEntriesOf` per Projects row; the config editor laying out its whole draft per rebuild.
2. Benchmark `Isolate.run` against a long-lived helper isolate for the minimap raster and the edge router (decision 14.g), if such a benchmark can be built; say so if it cannot. The numbers decide whether the two sites change or become exceptions to the `Isolate.run` rule (14.16).
3. Fix what the numbers show, in the order of cost. Candidates the report names: a value-equal menu state; narrower inspector listeners; a per-hunk hover notifier; `pinnedKeys` out of the child delegate; a memoised theme; `TransferableTypedData` for every reply; `FlatBufferBuilder::collapse()`; the summary diff without hunks; pending search entries dropped when superseded.
4. Rebuild limits in the gate: each fix of item 3 that narrows a rebuild gets a widget test that counts the builds during the interaction and asserts an upper limit, so the next widening fails. Flutter reports every rebuilt widget through `debugOnRebuildDirtyWidget`. First check on one site that the count is the same on every run; if it is not, say so and keep that number in the story only.
5. Paint scope, which a narrower rebuild does not change. Look at the running app with `debugRepaintRainbowEnabled` at three candidates: the controls that animate without end (`ZsSpinner`, `ZsSkeleton`, `ZsProgressBar` have no boundary of their own), a hover in the diff, and a panel while the graph animates. Add a `RepaintBoundary` only where the debug counts of `RenderRepaintBoundary` show that one side paints without the other (`debugAsymmetricPaintCount` against `debugSymmetricPaintCount`); a boundary costs a layer. The graph cards, the minimap, `ZsSheet` and `ZsCanvas` already have one. Glass is not a candidate: its blur is computed again whenever what lies under it changes (`docs/perf/glass-profile-2026-11-02.md`: about 3.3 ms of raster time per frame). Where a boundary lands, a widget test asserts that the neighbour is not marked for paint after the interaction.
6. `cargo make perf`: a task that runs fixed scenarios in profile mode and writes the build and raster times per frame beside those of the run before, into `docs/perf/`. It builds on `app/integration_test/glass_profile_test.dart`, which collects `FrameTiming` already. Scenarios: scroll the large recorded graph, open the inspector on a large diff, hover through that diff, type into the search. The task is not part of the gate: times vary from run to run, and a run takes long.

**Non-goals.** A fix without a number. A time limit in the gate.

**Depends on.** 14.12 for the reply path; 14.13 for the inspector and canvas.

**Witnesses.**
- Before and after numbers for every fix.
- No behaviour change.
- A rebuild-limit test fails when the fix it guards is taken back. Run once by hand and reverted; the story notes say so.
- `cargo make perf` run twice in a row prints the second run's numbers beside the first's.

**Related:** `docs/perf/`.

---

### Story 14.15: `zanshin_ui` — token tables from the DS, duplicate state machines merged [refactor] [UI]
*(Added 2026-11-30, Claude — code review.)*

**Motivation.** `zs_colors.dart` writes each of 156 tokens about nine times by hand; the menu session and the resize drag exist twice (report §3).

**Scope.**
1. `ZsColors`, and if it pays `ZsMetrics`, `ZsElevation` and `GraphTheme`: generated from `design_system/tokens/*.css` as committed output, or held in an enum-indexed list so `lerp`, `==`, `hashCode` and `copyWith` are loops. Propose one before building.
2. One menu session controller for `ZsMenuAnchor` and `ZsSelect`; one drag core for `ZsResizeEdge` and `ZsSplitDivider`.
3. `zanshin_ui` no longer depends on `zanshin_settings` for `AccentSource`.
4. If a table stays hand-written: a test per field that `copyWith`, `lerp`, `==` and `hashCode` include it, as `GraphTheme` has. The second pass counted every field and found none missing (report §9.1); nothing in the gate would catch the next one.

**Non-goals.** New tokens or controls.

**Depends on.** 14.6.

**Witnesses.**
- The token tests against the DS CSS pass unchanged.
- Marionette on the catalogue: the state matrices of the touched controls look as before.

**Related:** the `design-artifacts` skill.

---

### Story 14.16: The documents say what the code does [docs]
*(Added 2026-11-30, Claude — code review.)*

**Motivation.** `project-context.md` is the binding rule file and describes things that do not exist; at 998 lines it no longer fits one read (report §6).

**Scope.**
1. `project-context.md` states the current rules once: no amendment history in the rules (that goes to an ADR or a changelog section at the end), and the file fits one read. Correct at least: `max_width` (120), the dependency list (`rmcp`, `insta`, `tokio`), `zanshin-mcp` marked as planned, the crate list, the watcher's channel, the SDK and `ffigen` versions, `crates/zanshin-jj/src/cancel.rs` as an allowed place for `unsafe` (decision 14.g), the FFI naming rule "the jj command path, verbatim" (decision 14.f), the dates in the front matter. The `Isolate.run` rule for the minimap and the router is written after 14.14's benchmark.
2. `CLAUDE.md` and `project-context.md` name `frontend/` among the jj source folders.
3. One sweep (decision 14.b): story and epic references leave the comments, the `.fbs` schema and the ARB descriptions; jj anchors name the pinned tag once per file. The generated header, bindings and accessors are regenerated.
4. The "jj-lib shortcut" in `CLAUDE.md` and `project-context.md` names `$CARGO_HOME/registry/src/` with `~/.cargo` as its default. On Ralph's machine `CARGO_HOME` points elsewhere, and `~/.cargo/registry/src` holds no jj-lib 0.47.1.
5. References to things that are gone (report §6, §9.4): `spikes/graph-layout-lab/` in `route_classes.dart`, `layout_engine.dart` and `docs/graph-layout.md` (14 lines); the root-merge refusal in the doc comments of `revert.rs`, `duplicate.rs`, `repo.rs`, `rebase.rs` and three rows of the oracle's `refusal_order.rs`, after checking each against v0.47.1; `remote.dart:22-23`; the counts in `request_bytes.dart:22-27`; `dsSyncedThrough`.
6. Doc comments that describe an older state (report §10.7; the third-pass reports list each line): in `repo_handle.dart` the five "no warning" notes and the `lastPrecondition` list; nine in `worker_command.dart`; about fifteen in `crates/zanshin-ffi/src` and `schemas/envelope.fbs`, among them the request-kind note that omits `MovementRequest`; the wrapper counts in `docs/ffi-abi.md`; what `project-context.md` says the oracle reads; the fixture-hash note in `gen_fixture.rs`.
7. Done ahead of this story on 2026-12-01, at Ralph's request, so that the stories of this epic already run under it: the "Testing Rules" of `project-context.md` hold the four rules the review of the tests led to (report §11, §12), and `/story-loop` carries a witness rule in its story-run and closing-run prompts and checks the spec's witness entries (`.claude/skills/story-loop/SKILL.md`). What is left for this story: the stand-in rule names the conformance test once 14.24 has built it, and the block loses its date when item 1 moves the amendment history out of the rules.

**Non-goals.** `epics.md`, the ledger and the story files.

**Depends on.** 14.14's benchmark, for the `Isolate.run` rule only.

**Witnesses.**
- Each corrected statement is checked against the file it describes.
- `rg` finds no `Story N` or `Epic N` in a comment of the swept folders.
- The four test rules in `project-context.md` and the witness rule in the story-loop say the same thing.

**Related:** 14.9, 14.24.

---

### Story 14.17: Card, bookmark and ref actions reach the commit the user picked [fix] [UI]
*(Added 2026-11-30, Claude — code review, second pass.)*

**Motivation.** Four findings of the second pass where an action names its target by something that can mean another commit (report §9.2): typed text the backend reads as an id (N1), a commit id the pre-verb snapshot has just replaced (N2), the first shown ancestor in place of the parent (N4), a symbol jj resolves as a tag first (N5). Two reviewers also found a node key read as a change id in five places (report §9.4).

**Scope.**
1. N1: `bookmark move --to` takes a revset through schema, FFI, `zanshin-jj`, handle and action, as `jj bookmark move --to` does and as `new` already takes `revsets`. The "Move to…" sheet offers `--allow-backwards`, as the move picker does. A drag keeps sending the card's key.
2. N2: reproduce first; the report rates it plausible. If it reproduces, a verb on the working-copy card of a divergent change acts on `@` as it is after the pre-verb snapshot. Propose one of two ways before building: the UI sends `@` for that card, or the adapter maps the replaced commit id to its successor.
3. N4: the destination of `jj squash -r X` comes only from a direct first-parent edge of a node with one parent. Without one there is no flash and no selection move, and the toast says "into its parent".
4. N5 (decision 14.j): jj's rule stays, so "New change here" on a bookmark row keeps sending the name and means the tag when one has that name. The row shows a hint when a tag has the bookmark's name (or `name@remote`); its wording and place are proposed in the design first.
5. A parent shown under its commit id (divergent or hidden) is found by the inspector's meta line, the move picker's row and the gap callout. A toast shortens such a key as `graphShortIdOf` does.
6. Small items of the same files (report §9.4): the tag popover's Track and Untrack rows show their jj command; `_CountStatus` formats its counts as the search field does; the inspector's chips and its absent parent open their menu from the keyboard; the three strings joined or case-folded in code become ARB entries.
7. T2 (decision 14.h): the note in the menu of an immutable card reads "Immutable · ‹reason›", as Story 10.15 and the design system's card show (`card-menu.card.html:51`). The reason is the one `ImmutableReasonBuilder` gives the card's flag; until it has loaded, the note reads "Immutable". The test that expects the bare word changes (`graph_card_menu_test.dart:155`, `:174`).
8. The stand-ins of the card-menu tests (T10–T12): the action stand-in can refuse and return a no-op, and a test compares the action's fields where two actions print the same command; the bookmark and tag rows of the fixtures point at change ids; one fixture has a card whose key is not its change id, and a hidden card. The fixtures of the action, drag, toast and inspector tests get the same card and one edge that is not direct (T46); `handLayout(indirect:)` exists and no test in these files uses it.
9. Three reports of a reviewer; reproduce first. P3: the Undo and Redo toasts cut a commit-id key too; today they cut only ids of 32 letters (`graph_toasts.dart:517-524`), and the test expects a full id that its ten-letter fixture ids let through (`graph_toasts_test.dart:345`; T35). P4: `GraphRevert` and `GraphNew()` without a target send `@`, as the command they show does, not the change id read from `status()` (`graph_actions.dart:963`, `:1053`). P9: the inspector asks `changeActions` with the same id it runs the verbs with.
10. P11 (decision 14.l): for a bookmark on a divergent change, the row's pick selects the card of the commit the bookmark points at, and New's pending card hangs on that card. Today both use the first commit of that change in the layout. `Bookmark.target` holds a change id only; propose the smallest way to the commit before building: a commit id on `Bookmark` through schema, FFI and bridge, or the commit from the lookup the list model already runs. Story 10.14 (f) gets a dated note.
11. Decision 14.o: a verb that changes nothing shows the CLI's wording for that verb; today every such toast reads "Nothing changed." (`graph_toasts_test.dart:591-598`). The story lists the wordings from the CLI at the pinned tag, one per verb the app runs, and the pin-bump steps in `project-context.md` name the list. The comment at `graph_toasts.dart:214` is corrected with it.

**Non-goals.** Splitting `graph_card_menu.dart` (14.13). Ref-name rules per path component (report §9.4): first check whether the Refs Study chose the whole-name rule.

**Depends on.** Ralph's go on the hint's design, for item 4 only.

**Witnesses.**
- N1: an oracle scenario for `bookmark move --to <revset>`, and a test from the sheet to the handle that types `@-` and confirms with ↩. Today's test types and never confirms (`graph_card_menu_test.dart:1445-1462`).
- N2: a divergent `@` with a changed tracked file; the verb's operation names the commit that holds the change.
- N4: a view that hides the parent; toast, flash and selection.
- N5: a bookmark and a tag `v1` on different commits; the row shows the hint, and the new change's parent is the tag's commit, as with `jj new v1`.
- P11: a divergent change with a bookmark on its second commit; the pick selects that card.
- Marionette: Move to… with `@-`.

**Related:** 14.4, 14.5, 14.13.

---

### Story 14.18: Push sheet — Allow, rename and keys work [fix] [UI]
*(Added 2026-11-30, Claude — code review, third pass.)*

**Motivation.** Six findings in `push_sheet.dart` (D16–D21, report §10.4). Two block a path the design system calls the normal case: a change without a description cannot be pushed from the sheet, because "Allow" never enables its checkbox (D16), and "Rename mine…" cannot be confirmed with the name it proposes (D17). Claude read both chains.

**Scope.**
1. D16: a checkbox gets its `disabledReason` only while it is disabled (`onChanged == null`), on ref rows and on the change row. The test helper measures "enabled" on the control, not as `onChanged != null`.
2. D17: the proposed name goes to `GraphNameSheet.initialText` (as if typed), not to `GraphNameRequest.initialText` (the current name), so ↩ confirms `jj bookmark rename fix fix-2`.
3. D18: ↩ and Esc reach the sheet whichever control has focus; Push takes focus again when it turns enabled while the scope itself holds it. Reproduce first: it is read from Flutter's focus rules only.
4. D19: one `ready` rule (phase ready and no fix-it running) for the remote chips, the mode chips, Allow and the change checkbox.
5. D20: a rename confirmed while the sheet re-plans is not dropped. D21: the rename popover is keyed by its row.
6. Taking an Allow back (decision 14.n): today the Allow chip goes once it is tapped, so an Allow tapped by mistake stays until the sheet is closed. Before this story is built, Claude shows Ralph the case in the design, with a proposal for a chip that can be switched off again; he decides then. Without his yes nothing changes here. The other small item of report §10.7 stays optional: the tone of an action line from a typed kind, not from its text prefix.
7. The stand-ins of the push tests (T8, T9): `FakeRemoteSync` can hold a dry run, so a test can act while the sheet re-plans (D20); the conflicted, untracked and remote-untracked rows of the fixtures carry the fields the bridge sends with them (`explicitRefusal`, the class).

**Non-goals.** Splitting `push_sheet.dart` (14.13). The Fetch chip in the done state (not asked for by the story that built the sheet; a design question).

**Depends on.** Ralph's answer after the design round, for item 6 only.

**Witnesses.**
- D16: in a widget test, a change plan rejected for `noDescription`; tap Allow, tap the change checkbox, expect `model.changeOn` and the command with `--allow-empty-description`. The story that built the sheet proved this against the model only, and no widget test taps an Allow chip.
- D17: open "Rename mine…", send ↩ without typing, expect `rename fix fix-2`. Today's test types another name before it confirms (`push_sheet_test.dart:996-1010`).
- D18: tick a row with the pointer, let the check finish, send ↩, expect a push; an empty plan, send Esc, expect the sheet to close.
- Marionette: push a change without a description from the sheet.

**Related:** 14.3 (A5, A7), 14.13.

---

### Story 14.19: Rail panels — flyout, bookmark rows, undo timeline and shell widths [fix] [UI]
*(Added 2026-11-30, Claude — code review, third pass.)*

**Motivation.** Nine findings in the floating shell, the bookmark and tag lists and the undo timeline (D7–D15, report §10.3). D7 makes the row menu's verbs fail in a narrow window, where the pinned panel shows as a flyout.

**Scope.**
1. D7: a tap in a menu or popover opened from the flyout does not close the flyout. Reproduce first in a window narrower than the collapse width; check the Masks… popover and the options menu of the operation view in the same run.
2. D8: a local bookmark's row state compares with the first tracked remote that is not in sync; zero or unknown distances on both sides are not "diverged".
3. D9: the newest operation row keeps its element when an operation lands, so focus on Undo, Redo or Restore survives. Check whether a landing operation can move another row's Restore under a resting pointer; if it can, propose a guard before building one.
4. D10: a closing inspector keeps its effective width during its exit while a panel is pinned. D11: the panel's maximum is computed with the inspector at its minimum, and the inspector's with the panel at its minimum.
5. D12: Back from "Show changes" returns to the row it was opened from, at the same scroll offset. D14: an older operation row shows that it has focus.
6. D13: the bookmark and tag row menu opens from the keyboard, and the row's verbs are custom semantics actions, as Restore already is in the undo timeline.
7. D15: a confirmed delete or rename that the runner refuses says so.
8. The stand-ins of the panel tests (T40–T42): one test mounts a real panel body in the flyout, below the collapse width; the timeline stand-in can accept a verb and land an operation; the runner stand-in of the bookmark tests can be busy and can be held.
9. Three reports of a reviewer; reproduce first. P2: a read error that is not "stale" clears the stale state of the undo timeline and of the list model; today `_stale` stays set and the timeline keeps its stale notice over the error (`undo_timeline_model.dart:158-165`). P8: an older operation row offers "Show changes" to VoiceOver, with item 6. P10: the undo guard and the Undo name when the target lies beyond the loaded page of 50 operations.

**Non-goals.** Splitting `operation_changes_model.dart` (14.13). The calm hold for the rail panels' menus (report §10.7; the closed ledger item on the shell's calm hold for Zs menus, popovers, selects and sheets covers other slots, see tag `v6-final`).

**Depends on.** Nothing.

**Witnesses.**
- D7: at 1000 px, pin Bookmarks, secondary-tap a local row, tap Rename…, pump 300 ms, expect the name sheet.
- D8: `bookmarkRowState` with a synced `origin` and an `upstream` that is behind.
- D9: focus Undo, send ↩, let the source return a new head, expect focus on the same button.
- D10, D11: `ShellLayout.resolve` at 1150 px and 1100 px. `shell_layout_test.dart:102-108` and `pinned_panel_test.dart:117-129` expect today's formula (T26); they change, and Story 11.3 item 11 gets a dated note.
- D8: `list_model_test.dart:443-448` expects `diverged` for a tracked remote tag without distances (T27); it changes.
- D12: `operation_changes_model_test.dart:518` expects focus on the list after Esc (T28); it changes, and the log of the test is long enough to scroll.

**Related:** 14.6, 14.13, 14.17.

---

### Story 14.20: Settings — what a page writes is what jj reads [fix] [UI]
*(Added 2026-11-30, Claude — code review, third pass.)*

**Motivation.** Eleven findings in the Settings pages and the boot splash (D24–D34, report §10.5). Two change what jj reads: revset symbols are quoted by a rule wider than jj's identifier (D24), and string values go to `jj config set` as raw text, so a value is refused or stored as something else (D25). Claude read both chains.

**Scope.**
1. D24: bookmark chips and trunk choices quote names with `jjRefSymbol`'s rule; `name@remote` quotes each part. The one quoting home of 14.13 item 5 then holds this copy too.
2. D25: for a string-typed key, Settings sends a TOML basic string (escaped `\` and `"`); `git.fetch` and the integer keys stay as they are. The Result line and the bytes sent agree.
3. D31 (decision 14.j): jj's rule stays, so a bookmark chip keeps writing `present(<name>)` and means the tag when one has that name. The Immutable page shows a hint on such a chip; its wording and place are proposed in the design first, together with the row's hint of 14.17 item 4.
4. D32: a `present(…)` term is read as a chip only when its inner text is one identifier or one string literal; otherwise it stays custom, so `parse(alias).compose() == alias`.
5. Config file page. D26: Show and the jump after a refused save bring the marked line into view. D29: the changed-on-disk notice is cleared when the file equals the saved text again, or Reload reads the file.
6. Remotes. D27: an open form keeps its State when the list changes above it (key the wrapper in `SettingsGroup`). D28: the group drops a form whose remote is gone. D30: VoiceOver reads the push URL when it differs.
7. D33: the author fact takes no gap while it shows nothing. D34: an error of the splash cannot block the main window, and a failed main window does not leave the splash up; first find out whether one of these calls can fail. Decision 14.m: `splashIndicatorMinShow` is 1 s, as the spec says; its comment loses the sentence about the card being worked on (`zanshin_boot_sequence.dart:18-21`).
8. The stand-ins of the Settings tests (T6, T7, T14). The config stand-in has a quoting rule of its own; propose one of two ways before building: it applies jj's rule (a TOML value if the text parses, else a string), or the tests that read a value back move to a real worker. `configUnset` fails for a key the file does not hold, as jj does, and a write records its repository. The revset stand-in refuses a symbol the test did not register, and offers a bookmark whose name needs quotes. A stand-in can hold its answer, so a test sees the page between two verbs (D28).
9. The tests that pin the raw text change with item 2 (T3: `settings_window_test.dart:273`, `:309`, `:793`, `:806`, `:897`). Story 11.7's witness "with the typed value" gets a dated note that the value is sent as a TOML string.
10. Three reports of a reviewer; reproduce first. T5: the Custom field of Immutable commits is checked as the whole alias the page would write, as Story 11.7 asks, not as the typed term alone (`settings_immutable_page.dart:172`). `tomlString` shows a text with a backslash as invalid TOML (`immutable_heads.dart:205-209`). Trunk › Custom with an empty field removes, in the repo scope, a value that the user scope holds (`settings_project_tab.dart:215-217`).

**Non-goals.** A source hint for a value that a workspace-scope or environment value overrides, and a "jj's default" entry in the trunk select (report §10.7; design questions).

**Depends on.** Ralph's go on the hint's design, for item 3 only.

**Witnesses.**
- D24: `const ImmutableHeads(bookmarks: ['c++20', 'foo-', 'a@b']).compose()` quotes all three; with the stock CLI `jj log -r 'present(c++20)'` is a syntax error.
- D25: Identity › Name `Jane Doe [C]` is saved and read back unchanged; Trunk › Custom `"my trunk"` is stored with its quotes.
- D29: edit, change the file to X and back, Reload, expect the saved text.
- One test from a Settings page through a real worker: the page writes a name and a trunk alias, `jj config get` and the alias resolution read them. `repo_settings_reads_test.dart` already starts a real worker.
- Marionette: add the bookmark `c++20` on Immutable commits, then open the graph.

**Related:** 14.1 (J1: all switches off writes `none()`), 14.13, 14.17.

---

### Story 14.21: The parity oracle compares what its scenarios claim [fix]
*(Added 2026-11-30, Claude — code review, third pass.)*

**Motivation.** The oracle's machinery has no fault that makes a scenario pass by construction, but its captured state leaves out what some scenarios are named for (D35–D43, report §10.6). The pilot then read all 511 scenarios (T20–T25, report §11.5): no scenario states the outcome it expects, and three more things are never compared. The house rule of this epic leans on the oracle: every CLI-parity fix gets a scenario.

**Scope.**
1. D35: the state gets an aspect for remote bookmarks and remote tags with their tracking state, and one for local tags.
2. D36: an aspect "conflict labels" per conflicted commit, so a labelled merge is compared when the commit is not `@`. Compare the label strings of `squash_split.rs` and `select_tree.rs` with the CLI in the same change.
3. D37: the two timestamp scenarios start from a fixed author timestamp, so "updated" and "kept" read differently.
4. D38: the three root-merge rows of `refusal_order.rs` are deleted or rewritten, and `revert_root_merge_refused` gets a name that says both sides succeed.
5. D39: a test asserts that the scenario table and the id list have the same length. D43: `creation_read_back` checks that `jj bookmark list` ran.
6. D40: the test helper builds a conflicted ref without removes, as jj does. D42: the driver and `pin_test_env` remove `JJ_EDITOR`, `JJ_TIMESTAMP`, `JJ_OP_TIMESTAMP` and `JJ_RANDOMNESS_SEED`.
7. D41: the six jj crates below `jj-lib` and `jj-cli` are pinned exactly in `[workspace.dependencies]`, or a test reads their versions from `Cargo.lock`. The pin-bump steps in `project-context.md` name them.
8. T21: `Scenario` gets a field for the outcome it expects: done, no-op or refused. The comparison fails when both sides agree on another outcome, so a scenario named `_refused` can no longer pass because both sides succeed, or because the CLI refuses with a usage error after a pin bump. Fill the field for all 511 scenarios from what they do today, and list every scenario whose name and outcome disagree for Ralph.
9. T20: an aspect for the operation the working copy is recorded at, built on `wc_op_label`, so a verb that writes its operation and leaves the working copy on the old one fails in every scenario and not only in the 26 that read it back.
10. T22: the scenarios that exist for a return value compare it: the colocation status and the two short-prefix interdiff scenarios. `colocation_outcome` keeps the value and not only whether an error came.
11. T23: one scenario each for a squash and a split that end in a conflict, so the conflict labels set by hand in `squash_split.rs` and `select_tree.rs` are produced and compared. Needs item 2.
12. T24: `describe_environment_trailers` describes a commit that is immutable or the working copy, so its two aspects can differ.

**Non-goals.** Comparing commit predecessors, signatures, operation hostname and username, the kind of a refusal beyond item 8, or the executable bit in every scenario (T25; report §10.7): propose them after item 1 shows what a new aspect costs in ledger entries. Scenarios for the verbs and options that have none (report §11.5): a fix story adds the scenario its finding needs.

**Depends on.** Nothing. Do item 1 before a 14.1 or 14.2 scenario that needs the remote view.

**Witnesses.**
- D35: with `op_revert --what remote-tracking` made to leave `b-mark@origin` untracked, `op_revert_what_remote_tracking` fails.
- D36: with the label text in `revert.rs` changed, `revert_conflict` fails.
- D37: with the author update dropped from `update_author_timestamp`, the scenario fails.
- T21: with the expected outcome of `revert_root_merge_refused` set to refused, the scenario fails (both sides succeed, D38).
- T20: with the working-copy update skipped after one verb's transaction, a scenario without a read-back fails.
- Each witness is run once by hand and reverted; the story notes say so.
- `cargo make test` is green; new differences are fixed or recorded in the oracle's ledger with a reason.

**Related:** 14.1, 14.2, 14.16.

---

### Story 14.22: Tests fail on what their names claim [test]
*(Added 2026-11-30, Claude — code review, pilot on the tests.)*

**Motivation.** The pilot and the round after it found tests that cannot fail on what they are named for, and helpers that measure a stand-in for the thing asserted (T15–T19, report §11.3 and §11.4; T49–T56, report §12.4). The stand-ins that hide a known defect are corrected in the fix story that needs them (14.3, 14.4, 14.5, 14.17–14.20); this story holds the rest.

**Scope.**
1. T15: in `remote_sync_test.dart` the plain push, `--tracked` and `--deleted` each get a repository in which their plans differ, so swapped flags fail.
2. T16: the rig of `sync_model_test.dart` has a row that can be pushed, so `canPush` is true before and after the fetch and false during it.
3. T17, T18: the card-menu loop runs the items it lists before it expects nothing ran; the list checked at `graph_card_menu_test.dart:836-838` is filled on one of its two paths; the stand-in at `:1125-1132` throws only where the test says so; `graph_move_sheet_test.dart:232-236` counts repeats on the list, not on a set.
4. T19: the five Settings assertions the report lists assert what their test names say.
5. Helpers read the control: `checkbox()` reads whether the control is disabled, `rig.tap` fails on a blocked control, `numbers()` sees separators. A widget test named for a control reads the control and not the model.
6. One test each for the gaps no fix story owns (report §11.7): the push sheet's mode chips, Done, progress and check row; "Rename…" confirmed through the name sheet's main button; the Settings writes of Trunk › Custom, Fetch from, Push to and the project's Email.
7. T54: the tests of `graph_actions_test.dart` run against the real worker, but several pick a source and a target that equal jj's defaults. They get arguments that differ from the defaults: a squash into a commit that is not the parent, with a second file that stays behind; `bookmark move --to` a commit that is not `@`; `new -A` with the child's new parent checked; `-r` and absorb's `--from` on a commit that is not `@`. One new test each for `--allow-backwards`, `--from`, `GraphNew(parents:)` and a rename that overwrites.
8. T49–T52, in `graph_inspector_test.dart`: the squash form is edited before Save; ⌘↩ saves the describe form and runs the composer and the squash form; the remote chip's payload is read while the pointer is down; the three tests of T52 assert what they are named for.
9. T53, T55, in `graph_drag_test.dart`: the held-reload test runs a verb; `drop-menu.txt` holds the three diff rows too, so the pinned CLI runs their commands.
10. T56, in `projects_window_test.dart`: the inactive-window test reads a row; the cancelled-picker test checks that the picker was called.

**Non-goals.** Reading the tests that are still unread (report §12.8). Mutation testing of the Rust code (14.23). Loose matchers (`findsWidgets`, `isNotNull`) outside the tests this story touches.

**Depends on.** Nothing. After 14.3, 14.4, 14.5 and 14.17–14.20 it does not rewrite a test a fix is about to change.

**Witnesses.**
- For each changed test, the story notes name the one-line change to the production code that makes it fail. Each is run once by hand and reverted.
- A test that fails after its repair shows a defect. The defect goes to the ledger, and the repaired test is committed together with its fix.

**Related:** 14.3, 14.5, 14.17, 14.18, 14.20, 14.21.

---

### Story 14.23: Mutation testing of `zanshin-jj`, on demand [test]
*(Added 2026-12-01, Claude — decision 14.k.)*

**Motivation.** About 80,000 lines of Rust tests are unread (report §12.8). The review of the UI tests showed that a green test does not prove the argument it is named for (T54). `cargo-mutants` answers the same question for the Rust code without reading: it changes the production code in small steps and reports each change that no test notices. Ralph wants it measured once and repeatable, as a `cargo make` task, with no throwaway code.

**Scope.**
1. A task `cargo make mutants` runs `cargo-mutants` on `crates/zanshin-jj`. An argument narrows the run to one file or module, so a single verb can be checked in minutes. Its settings (time limit per mutant, excluded paths such as generated code and `cancel.rs`' FFI) live in a file in the repo.
2. A missing tool is reported with its install command, as `gate-sweep` does for `cargo-sweep`; `docs/development-setup.md` names it.
3. The task is not part of `cargo make test` or `cargo make test-full`. The gate's rules (`crates/xtask/src/tasks/gate_plan.rs`) know the new settings file, so changing it does not run every step.
4. The first run covers `zanshin-jj`. Its result goes to the ledger: the mutants no test caught, by file. A test is written for each that would change what a verb writes, refuses or returns; each other one gets a line that says why it does not matter.
5. `docs/` gets a short page: how to run the task, how long a full run took, how to read the result.

**Non-goals.** A threshold in the gate. `zanshin-ffi`, `xtask` and the Dart packages: propose them after the first run shows what a run costs.

**Depends on.** Nothing.

**Witnesses.**
- `cargo make mutants` on one small file ends with a list of caught and missed mutants; a second run needs no manual step.
- With one assertion removed from a test by hand, the run reports a mutant it caught before as missed. Run once and reverted; the story notes say so.
- The gate plan for a change of the settings file alone names no test step.

**Related:** 14.10, 14.11, 14.21, 14.22.

---

### Story 14.24: Stand-ins are checked against the real thing; one fixture repository like a real one [test]
*(Added 2026-12-01, Claude — Ralph's question how to avoid reading all the code again.)*

**Motivation.** A stand-in with a rule of its own hid five of the 26 known defects the pilot looked at and eight of the 31 of the round after it (report §11.6, §12.5), and nearly every UI fixture has key, change id and commit id equal (T12, T46). The fix stories correct each stand-in, but nothing keeps it right afterwards. This story adds the two things that do.

**Scope.**
1. One recorded repository in `test-fixtures/repos/`, built by `cargo xtask gen-fixture` as the two graph recordings are. It holds what the uniform fixtures lack: a divergent change with a bookmark on its second commit, a hidden commit that a revset still shows, a tag and a bookmark of one name on different commits, a merge, a conflicted commit, an immutable commit with a mutable child, and a remote with one tracked bookmark that is behind and one that is not tracked. The ledger says the Dart API cannot make a divergent change (`deferred-work.md:1941`); the generator can.
2. The UI tests can use it: a hand layout recorded from that repository, in which key, change id and commit id differ where they do in jj, and a helper that opens the repository with a real worker. Propose first how a Dart test reaches the archive.
3. A conformance test per stand-in: the same expectations run once against the stand-in and once against the real worker. This story writes the harness and the cases for the stand-ins that 14.3, 14.18 and 14.20 have corrected by then: `FakeProjectsEnvironment` (config set, unset and list), `FakeProjectRepo` (calls after `close()`), `FakeRemoteSync` (the plans of the three push modes against a local bare remote).
4. The house rule of this epic gets its second half: a stand-in that a later story corrects gets its case in the conformance test in that story.

**Non-goals.** Replacing the stand-ins by the real worker: the widget tests stay fast. A mutation tool for Dart.

**Depends on.** 14.3, 14.18 and 14.20, for item 3 only.

**Witnesses.**
- With the config stand-in's old quoting rule put back, the conformance test fails. Run once by hand and reverted; the story notes say so.
- A test with a real worker reads the divergent change of the fixture and gets two commits with one change id.
- `cargo xtask gen-fixture` run twice gives the same repository, or the story says which ids move and why.

**Related:** 14.4, 14.5, 14.17, 14.19 (they use the fixture and add their stand-ins), 14.21, 14.22.

---
