# Zanshin — agent guide

Zanshin is a macOS app for the Jujutsu (jj) VCS: a Flutter UI on a Rust core. Claude builds
both, the UI only inside a story that asks for it. Ralph decides and reviews.

## Canonical rules

`_bmad-output/project-context.md` holds the rules for writing, testing and committing code
here. Its list of standing documents names the other three: architecture, design rules,
glossary. **Read it before writing code.** When a rule there conflicts with an older doc,
project-context.md wins.

## jj source reference (local, read-only)

A checkout of the upstream **jj** monorepo lives at `../jj` (sibling of this repo).
It contains `../jj/cli/` (the jj CLI), `../jj/lib/` (jj-lib) and the crates split off from
them, among them `../jj/core/` (jj-core: `merge`, `backend`, `op_store`, `repo_path`, … which
jj-lib re-exports under their old paths) and `../jj/frontend/` (jj-frontend: `runner`,
`revset_util`, `workspace_env`, … which the CLI builds on). The CLI (`cli/`, `cli_util`) is
the high-value part: it is the prior art for the operation API (ADR-0003). `../jj` already
caught a wrong jj-lib entry-point guess once.

What Zanshin takes over from the CLI, and what not: project-context.md § zanshin-jj.

- **Read at the pinned tag, not the working tree:** `git -C ../jj show vX.Y.Z:<path>`
  (currently `v0.48.0`, matching the `jj-lib =0.48.0` pin in the root `Cargo.toml`) — e.g.
  `git -C ../jj show v0.48.0:lib/src/workspace.rs` or `:cli/src/commands/git/init.rs`.
  The working tree may sit on `main`, ahead of the pin — those APIs need not match what
  we build against. Bump the reference tag in lockstep when the `jj-lib` / `jj-cli` pin
  moves (the parity oracle, `crates/zanshin-parity`, runs the stock CLI at that pin; the
  pin-bump steps are in project-context.md § zanshin-jj).
- **jj-lib shortcut:** the same crates are also vendored version-exact at
  `$CARGO_HOME/registry/src/*/jj-lib-<version>/src/…` (`jj-core-<version>`, `jj-cli-<version>`
  and the others beside it) — literally the released code cargo compiles, so `Read` it directly
  (no `git show`, no tag-drift risk). Without `CARGO_HOME` in the environment the folder is
  `~/.cargo`. Check the version in the path: an old folder can lie beside the pinned one.
- **Optional convenience only** — the build never depends on `../jj`. If absent, fall
  back to the vendored crate + the jj source on GitHub at the tag.

## The quality gate is the definition of done

`cargo make test` is the single local quality gate (there is no CI — GitHub is
code storage only). Run it — and make it pass — before considering any code
change complete. project-context.md has its steps (§ The gate), the rules for coverage
(§ Coverage ratchet) and the place of each test (§ Test layout).

Inside a `/story-loop` the full gate runs once, at the end of the loop (Ralph, 2026-10-20).
The runs before it verify with targeted checks, as `.claude/skills/story-loop/run-rules.md` says.

## Think Before Coding

**Don't assume. Don't hide confusion. Surface tradeoffs.**

Before implementing:
- State your assumptions explicitly. If uncertain, ask.
- If multiple interpretations exist, present them - don't pick silently.
- If a simpler approach exists, say so. Push back when warranted.
- If something is unclear, stop. Name what's confusing. Ask.

## Simplicity First

**Minimum code that solves the problem. Nothing speculative.**

- No features beyond what was asked.
- No abstractions for single-use code.
- No "flexibility" or "configurability" that wasn't requested.
- No error handling for impossible scenarios.
- If you write 200 lines and it could be 50, rewrite it.

Ask yourself: "Would a senior engineer say this is overcomplicated?" If yes, simplify.

## Surgical Changes

**Touch only what you must. Clean up only your own mess.**

When editing existing code:
- Don't "improve" adjacent code, comments, or formatting.
- Don't refactor things that aren't broken.
- Match existing style, even if you'd do it differently. Where older code
  breaks a lint or a rule in project-context.md, follow the lint or rule, not
  the code — in the lines you write or rewrite; don't sweep untouched code
  (example: story and epic references in comments, `Story 11.32`;
  project-context.md § Code Quality & Style Rules).
- If you notice unrelated dead code, mention it - don't delete it.

When your changes create orphans:
- Remove imports/variables/functions that YOUR changes made unused.
- Don't remove pre-existing dead code unless asked.

The test: Every changed line should trace directly to the user's request.
