---
id: 59
type: story
title: "A Dart test run never writes into the developer's jj config [test]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R22]
after: []
refined: true
hitl: false
risk: low
---

# A Dart test run never writes into the developer's jj config [test]

## Description


*(Added 2026-12-07, Ralph — found while looking for open points after the loop 14.51–14.54.)*

**Motivation.** On 2026-12-07 `~/.config/jj/repos` held 1,052 folders; 17 belonged to real projects, the rest to repositories in temp folders. jj keeps a repository's config there unless `XDG_CONFIG_HOME` points elsewhere. The gate pins it to `target/test-xdg-config` (`cargo make test-app`, `test-core`, `coverage`); a plain `flutter test <file>`, which the story loop's gate rule asks for, does not. Some tests then skip or fail (`unpinnedJjConfigSkip` in `app/test/helpers/pinned_jj_config.dart`; `fail('XDG_CONFIG_HOME is not pinned …')` in `packages/zanshin_core/test/worker/`). These have no such guard, or not for every test. New folders of one plain run each on 2026-12-07:
- `app/test/features/settings/settings_real_worker_test.dart`: 2
- `app/test/features/settings/repo_settings_reads_test.dart`: 1
- `app/test/features/projects/worker_project_repos_test.dart`: 2
- `packages/zanshin_core/test/worker/metaedit_duplicate_fix_test.dart`: 8
- `packages/zanshin_core/test/worker/select_tree_test.dart`: 2
- `packages/zanshin_core/test/worker/movement_test.dart`: 1
- `packages/zanshin_core/test/worker/mutate_test.dart`: 1

Other test files were not tried. Such a run also reads the developer's own jj config.

**Scope.**
1. Find every Dart test file that writes there: run each file of `app/test` and `packages/zanshin_core/test` that starts a real worker without the pin, and count the folders.
2. None of them writes into the developer's jj config. Without the pin such a test skips or fails before its first write.
3. A new test cannot bring this back unseen.
4. A single test file of `packages/zanshin_core` can be run with the pin, as `cargo make test-app <path>` does for `app`; `test-core` takes no path today. A targeted check then does not skip what it is meant to check.

**For the refine.** Item 2: skip or fail. Item 3: one shared way to open a real worker in tests that checks the pin, or a guard test that reads the sources. Item 4: the story loop's gate rule says `flutter test` for each touched Dart package (`.claude/skills/story-loop/SKILL.md`); whether it names the two pinned commands instead is Ralph's word.

**Witnesses.**
- A plain `flutter test` of `app` and of `packages/zanshin_core` adds no folder to `~/.config/jj/repos`. Seen adding folders before the change.
- The guard of item 3 is seen failing on a test without the pin check.
- Under the gate the same number of tests runs as before.

**Non-goals.** Rust tests, which pin their environment in `test_helpers`. Deleting the old folders, which was done by hand.

**Related:** 14.24.


## Requirements

"Pinned" means: `XDG_CONFIG_HOME` is the gate's `target/test-xdg-config`. "Plain" means: `flutter test` or `dart test`
without `cargo make`.

1. **Every test file that writes is known** (R22, C1)
   **Given** the test files of `app/test` and `packages/zanshin_core/test` that start a real worker
   **When** the story reproduces the defect
   **Then** each one runs once without the pin, and the plan lists the number of new config folders per file
   **And** these runs use a throwaway `XDG_CONFIG_HOME` that is not the pinned one, so they add nothing to the
   developer's `~/.config/jj`

2. **Without the pin, the test fails before its first write** (R22)
   **Given** a plain run
   **When** a test would start a real worker
   **Then** it fails before the worker starts, and the message names the pinned command for its package
   **And** no test is skipped because the pin is missing
   **And** tests that start no real worker run as before

3. **One way to start a real worker** (R22)
   **Given** a test in `app/test` or `packages/zanshin_core/test`
   **When** it needs a real worker
   **Then** it starts it through its package's shared helper, which checks the pin
   **And** the old checks (`unpinnedJjConfigSkip`, the single `fail('XDG_CONFIG_HOME is not pinned …')` lines) are gone
   where the helper replaces them

4. **A new test cannot go around it** (R22)
   **Given** a test file that starts a real worker without the helper
   **When** the package's tests run
   **Then** a guard test fails and names the file

5. **A single file runs with the pin, in both packages** (R22)
   **Given** a path to a test file or folder of `packages/zanshin_core`
   **When** the developer runs `cargo make test-core <path>`
   **Then** only that path runs, with the gate's pinned environment, as `cargo make test-app <path>` does for `app`
   **And** without a path it runs the whole suite, as today

6. **The gate runs what it ran** (R22)
   **Given** the pinned commands
   **When** both suites run
   **Then** the same tests run as before, plus the new ones, and none is skipped that ran before

## Boundaries

- Must not change: what a test checks; product code; the Rust tests, which pin their environment in `test_helpers`.
- The story loop's gate rule (`.claude/skills/story-loop/SKILL.md`) is not part of the story run. The loop's
  orchestrator changes it once this story is built.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md

## Notes

- Decided (Ralph, 2026-12-07): make a ticket, and delete the leftover folders of temp repositories now.
- Decision: 2026-12-07 (Ralph) — without the pin a test that starts a real worker fails, it does not skip; one shared
  helper per package plus a guard test; the story loop's gate rule names `cargo make test-app <path>` and
  `cargo make test-core <path>` once this story is built. Criteria 1–6 approved.
