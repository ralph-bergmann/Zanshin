---
type: initiative
title: "Zanshin: a macOS GUI client for jj, on a Rust backend the UI never has to work around"
sources:
  - _bmad-output/initiative-zanshin/prd-zanshin/prd-zanshin.md
companions:
  - _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md
after: []
risk: high
---

# Zanshin

## Description

Zanshin is a macOS-native Flutter GUI client for jj (Jujutsu), on a Cargo workspace (`zanshin-jj`
over jj-lib, `zanshin-ffi` as the one cdylib), a Dart worker-isolate bridge and `cargo-make` build
orchestration. The PRD scoped the backend; since 2026-09-26 and 2026-10-14 Claude also builds the
Flutter UI (Epics 10 and 11, Ralph reviews).

## Outcome

Ralph uses jj through a calm desktop GUI that does what the jj CLI does, and the backend is robust and
complete enough that the UI never has to work around missing Rust functionality.

## Requirements

- R1 (FR-JJ-1): Open repository at a given filesystem path; return opaque handle [P0]
- R2 (FR-JJ-2): Initialize new repository (with optional `--git` backend) [P0]
- R3 (FR-JJ-3): Clone from remote URL (delegates to jj's Git-clone via jj-lib) [P0]
- R4 (FR-JJ-4): Read working-copy status (changed files vs parent) [P0]
- R5 (FR-JJ-5): Resolve revset string → list of change IDs [P0]
- R6 (FR-JJ-6): Read change metadata: ID, parents, description, author, timestamps, signed-by, conflict-state, anonymous-yes/no [P0]
- R7 (FR-JJ-7): Read operation log: list of operations with timestamps and command summaries [P0]
- R8 (FR-JJ-8): List bookmarks (local + remote-tracking) with their target change IDs [P0]
- R9 (FR-JJ-9): List remotes with URLs (a Git-backed repo; a native-backend repo refuses as `jj git remote list` does (Ralph, 2026-10-26)) [P0]
- R10 (FR-JJ-10a): Mutating ops — essentials: `describe`, `new`, `edit`, `abandon` [P0]
- R11 (FR-JJ-10b): Mutating ops — advanced: `split`, `squash`, `rebase` [P1]
- R12 (FR-JJ-10c): Mutating ops — rare: `duplicate`, `restore`, `backout` [P2]
- R13 (FR-JJ-11): Bookmark ops: create, move, delete, track, untrack, forget [P1]
- R14 (FR-JJ-12): Conflict ops: report conflict files in a change; call `jj resolve` after external edit [P1]
- R15 (FR-JJ-13a): Remote op: `git fetch` with progress callbacks [P0]
- R16 (FR-JJ-13b): Remote op: `git push` with progress callbacks [P1]
- R17 (FR-JJ-13c): Remote-change poll (read-only, no download): ask a remote for its current ref advertisement (`git ls-remote` semantics — bookmark/tag names + target commit ids, **no objects transferred**) and diff it against the last-known `<name>@<remote>` targets in the jj view [P1]
- R18 (FR-JJ-14a): Op-log op: `undo` [P0]
- R19 (FR-JJ-14b): Op-log ops: `op restore`, op-diff [P2]
- R20 (FR-JJ-15): Settings access: read/write `user.email`, `user.name`, signing key config, defaults [P1]
- R21 (FR-JJ-16): Abstraction stability: any jj-lib API change is absorbed inside `zanshin-jj` — the public API of `zanshin-jj` itself stays stable as far as practical, so the FFI surface doesn't churn [P0]
- R22 (FR-JJ-17): Repository-kind detection: classify a filesystem path as a jj workspace (`.jj/` present), a (convertible) Git repo (`.git/` present, no `.jj/`), neither, or a missing path [P0]
- R23 (FR-JJ-18a): Convert an existing Git repository to jj in-place — **colocated** mode (`.jj/` created alongside the existing `.git/`; jj and git share the store, full history preserved, the `git` CLI keeps working) [P0]
- R24 (FR-JJ-18b): Create a **jj-native** (non-colocated) workspace from an existing Git repository at a **separate, user-chosen destination** directory (mirrors `jj git init --git-repo=<repo> <dest>`): the new workspace is jj-led and shares the source repo's Git object store, while the original repo stays a plain working Git repo [P1]
- R25 (FR-DF-1): Compute line-level hunks for a change (delegate to jj-lib), then enrich with word-level diff inside changed lines using `imara-diff` (Histogram algorithm) [P0]
- R26 (FR-DF-2): Emit syntax-highlight metadata per token using `tree-sitter-highlight` [P0]
- R27 (FR-DF-3): Output: structured data — Hunks → lines → segments; each segment has `kind` (Equal / Added / Removed) and optional `syntax_class` [P0]
- R28 (FR-DF-4): Diff between any two revisions (revset-resolved) [P0]
- R29 (FR-DF-5): Bundled tree-sitter grammars (initial Kern-Set, ~9): **Rust, Dart, TypeScript/JavaScript, Python, Markdown, TOML, YAML, JSON, HTML** [P0]
- R30 (FR-GR-1): Compute lane assignment for the full DAG using jj-lib's `default_index` / `dag_walk` [P0]
- R31 (FR-GR-2): Output: structured data — rows with `lane`, `edges_below`, `color_idx` [P0]
- R32 (FR-GR-3): Full lane-cache computed on repo-open and on every `op_heads` change [Replaced: ADR-0002, decision 4]
- R33 (FR-GR-4): Render-slice API: given a row range, return the slice of rows in O(slice-size) [Replaced: ADR-0002, decision 4]
- R34 (FR-GR-5): Performance: a 10k-commit repo produces a full lane-cache in < 1s (sub-budget of NFR-P-1's < 2s repo-open) [P0]
- R35 (FR-GR-6): Checkpoint-caching for very large repos (kicks in beyond the 10k-commit baseline NFR-P-1 covers) [P2]
- R36 (FR-FFI-1): Single cdylib crate that re-exports `extern "C"` API of all internal crates [P0]
- R37 (FR-FFI-2): Opaque handle types: repository handle, change-iterator handle, operation handle [P0]
- R38 (FR-FFI-3): Composite data for complex types crosses the boundary as **FlatBuffers** (single buffer); lone strings stay CString, scalars stay plain; no C struct mapping for graphs / diffs / change-metadata [P0]
- R39 (FR-FFI-4): Async signals from Rust to Dart via `NativeCallable.listener` [P0]
- R40 (FR-FFI-5): `notify-rs` watcher subsystem inside `zanshin-ffi`: watches `.jj/repo/op_heads/heads/` (primary) and `.jj/repo/working_copy/checkout` (heartbeat) [P0]
- R41 (FR-FFI-6): Watcher-event latency: from `op_heads` filesystem mutation to Dart callback invocation < 100ms (aligned with NFR-P-4 / FR-RX-1) [P0]
- R42 (FR-FFI-7): Watchman-availability check API [P1]
- R43 (FR-FFI-8): Progress callback contract: long-running ops accept a `NativeCallable.listener` and emit `{operation, progress, message}` events [P0]
- R44 (FR-FFI-9): Error model: every `extern "C"` function returns either success-with-handle or a structured error code + message [P0]
- R45 (FR-FFI-10): `zanshin_ffi_version()` returns the build's exact version + git SHA [P0]
- R46 (FR-MCP-1): Standalone Rust binary using `rmcp` [Declined]
- R47 (FR-MCP-2): Stdio transport [Declined]
- R48 (FR-MCP-3): Read tools: `status`, `log`, `show <rev>`, `diff <rev>`, `op_log`, `bookmarks`, `remotes` [Declined]
- R49 (FR-MCP-4): Write tools: `describe`, `new` in WIP [Declined]
- R50 (FR-MCP-5): Tool descriptions and parameter docs exist for every tool (basic discoverability) [Declined]
- R51 (FR-MCP-6): Structured-data resources: revset → JSON [Declined]
- R52 (FR-MCP-7): Bundled inside `Zanshin.app` [Declined]
- R53 (FR-MCP-8): Standalone usability: `zanshin-mcp` runs as a CLI binary independent of any GUI [Declined]
- R54 (FR-MCP-9): Same-repo concurrency: when GUI and MCP server operate on the same repo simultaneously, mutations from one are reflected in the other via the filesystem-watcher path [Declined]
- R55 (FR-BO-1): `cargo make build` produces an unsigned, unnotarized `.app` bundle suitable for local development [P0]
- R56 (FR-BO-2): `cargo make test` runs Rust workspace tests + Dart-bootstrap tests + `cargo deny check advisories bans` [P0]
- R57 (FR-BO-3): `cargo make sign` / `cargo make notarize` targets [P1]
- R58 (FR-BO-4): `cargo make release` orchestration (build → sign → notarize → appcast → tag → upload) [P1]
- R59 (FR-BO-5): Dart Hooks (`native_toolchain_rust`) integrate so Flutter's normal build flow ("flutter build macos") picks up the Rust artefact correctly [P0]
- R60 (FR-BO-6): Generated code (`ffigen` output, `cbindgen` headers) is committed to the repo [P0]
- R61 (FR-BO-7): Toolchain pinned: `rust-toolchain.toml` for Rust, Flutter/Dart versions documented at repo root [P0]
- R62 (FR-BO-8): Reproducibility (two-build SHA diff in CI) [P1]
- R63 (FR-DR-1): Apple Developer ID codesigning (`.app`, Rust dylib) [Deferred]
- R64 (FR-DR-2): Notarization via `notarytool`, stapled receipt [Deferred]
- R65 (FR-DR-3): Sparkle-based auto-update with signed appcast on GitHub Pages [Deferred]
- R66 (FR-DR-4): Update-check privacy (User-Agent only, no analytics) [Deferred]
- R67 (FR-DR-5): GitHub Releases automation on tag (`.app.zip` + checksums + appcast) [Deferred]
- R68 (FR-DR-6): Homebrew Cask [Deferred]
- R69 (FR-RX-1): `.jj/repo/op_heads/heads/` change → Dart callback fires [P0]
- R70 (FR-RX-2): External file edit → Watchman → jj auto-snapshot → new op → op_heads change → callback [Replaced: ADR-0002, addendum of 2026-09-23]
- R71 (FR-RX-3): MCP-server mutation → same filesystem-mutation path → same callback [Declined]
- R72 (FR-RX-4): Watcher recovers cleanly from temporary FS disturbances (network drives unmounting, Time Machine snapshots, etc.) without process restart [P0]

## Constraints

- C1 (PRD §3.2): code quality is production-grade from day one; scope and release readiness are WIP, breaking changes between WIP versions are allowed and callers update.
- C2 (PRD §3.2, FR-JJ-10a): every jj operation goes through jj-lib; no shelling to the `jj` CLI.
- C3 (PRD §3.2, §5.3): no telemetry, ever.
- C4 (PRD §3.2): macOS only.
- C5 (ADR-0001): composite data crosses the FFI as FlatBuffers; no panics cross the FFI.
- C6 (`_bmad-output/project-context.md`): the canonical implementation rules; `cargo make test` is the definition of done.

## Done when

- All jj read operations and the mutation surface of ADR-0003 are reachable through `zanshin-ffi` and the Dart bridge.
- The app's windows (Projects, the project window with graph and inspector, Settings) behave as the jj CLI does, checked by the parity oracle where it can see it.
- `cargo make build` produces an unsigned `.app` for local development (Epic 8).
- `cargo make test` is green.

## Boundaries

- Non-goals (PRD §3.2): Windows and Linux builds, Git-only repositories, PR and review tooling, telemetry.
- Deferred to the release phase (PRD §3.3, §4.7): codesigning, notarization, Sparkle auto-update, GitHub Releases automation, Homebrew Cask, reproducibility CI.
- `zanshin-mcp` was declined (v6 Epic 7, confirmed by Ralph on 2026-12-18). Story 14.16 removes the empty crate.

## References

- prd — _bmad-output/initiative-zanshin/prd-zanshin/prd-zanshin.md, §2 Success Criterion, §4 Functional Requirements
- architecture — _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md
- companion — _bmad-output/project-context.md (implementation rules)

## Notes

- Decision: 2026-12-01 — Epics 1–7 and 9–13 delivered or declined the requirements they covered and were removed before the migration to v7; their stories, specs and the closed ledger items are in tag `v6-final` (`git show v6-final:<path>`). Most R lines therefore have no entry.
- Decision: 2026-12-01 — epic ids keep their v6 numbers, so Story 14.3 is entry 3 of epic 14.
- Decision: 2026-12-01 — the v6 ledger `deferred-work.md` is gone (in tag `v6-final`). Follow-ups become notes on later tickets or new tickets, as the story loop describes (`.claude/skills/story-loop/SKILL.md`).
