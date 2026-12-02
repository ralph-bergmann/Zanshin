---
id: 24
type: story
title: "Stand-ins are checked against the real thing; one fixture repository like a real one [test]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R24]
after: [3, 18, 20]
refined: true
hitl: false
risk: low
---

# Stand-ins are checked against the real thing; one fixture repository like a real one [test]

## Description

*(Added 2026-12-01, Claude — Ralph's question how to avoid reading all the code again; refined 2026-12-02.)*

A stand-in with a rule of its own hid five of the 26 known defects of the pilot and eight of the 31 of the round after it (report §11.6, §12.5), and nearly every UI fixture has key, change id and commit id equal (T12, T46). The fix stories correct each stand-in, but nothing keeps it right afterwards. This story adds the two things that do: one recorded repository shaped like a real one, and a conformance test that runs the same expectations against a stand-in and the real worker.

## Requirements

1. **One fixture repository like a real one** (R24)
   **Given** `cargo xtask gen-fixture` builds a new recorded repository in `test-fixtures/repos/` as a plain `.tar`, so the system `tar` reads it without `zstd`
   **When** a test opens it
   **Then** it finds a divergent change with a bookmark on its second commit, a hidden commit that a revset still shows, a tag and a bookmark of one name on different commits, a merge, a conflicted commit, an immutable commit with a mutable child, and a remote with one tracked bookmark that is behind and one that is not tracked.

2. **The generator gives the same repository twice** (R24)
   **Given** the generator builds the new fixture twice
   **When** the two archives are compared
   **Then** they are byte for byte the same, with the operation timestamp and the archive's file headers pinned
   **Or** the plan says which ids or bytes move and why they cannot be pinned.

3. **A Dart test opens the fixture with a real worker** (R24)
   **Given** a Dart test helper that unpacks the archive with the system `tar` into a temporary folder and opens it with a real `ZanshinWorker`
   **When** a test reads the divergent change of the fixture
   **Then** it gets two commits with one change id.

4. **A layout recorded from the fixture** (R24, T12, T46)
   **Given** a layout for the UI tests recorded from the fixture repository
   **When** a UI test uses it
   **Then** key, change id and commit id differ wherever they differ in jj.

5. **The config stand-in conforms** (R24)
   **Given** one set of expectations for config set, unset and list
   **When** it runs once against `FakeProjectsEnvironment` and once against the real worker
   **Then** both pass
   **And** with the stand-in's `configUnset` made to succeed on a missing key, the conformance test fails; run once by hand and reverted, the plan's notes say so.

6. **The project-repo stand-in conforms** (R24)
   **Given** one set of expectations for `read`, `trackBookmarks` and a verb through `handle`, each called after `close()`
   **When** it runs once against `FakeProjectRepo` and once against a repository opened by the real worker
   **Then** both refuse these calls in the same way.

7. **The push stand-in's shapes conform** (R24)
   **Given** the push answers the tests feed `FakeRemoteSync` (`ralph()` in the push-sheet test, `_gitSwitcherPlan` in the widgetbook) for the bare, tracked, all and deleted modes
   **When** the real worker plans a push of a repository built to match them, against a local bare remote
   **Then** the fed answers equal the real plans, including the ancestry class of `main@origin`
   **And** the Track fix-it test gets its own fixture with the unclassified shape it needs
   **And** the stand-in's cancel rule matches the real `RepoRemoteSync`.

8. **The house rule gets its second half** (R24)
   **Given** the epic's constraint C2
   **When** the story is done
   **Then** C2 says that a stand-in a later story corrects gets its case in the conformance test in that story
   **And** `project-context.md` (Testing Rules) says the same.

## Boundaries

- Must not change: the widget tests keep using the stand-ins and stay fast; this story replaces no stand-in by the real worker.
- Must not change: the existing archives in `test-fixtures/repos/` and the tests that read them.
- Not in this story: a mutation tool for Dart; push modes other than bare, tracked, all and deleted.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, Requirements R24, Constraint C2
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §11.6 and §12.5

## Notes

- Related: 14.4, 14.5, 14.17, 14.19 (they use the fixture and add their stand-ins), 14.21, 14.22.
- Stand-in shape: ralph() in push_sheet_test.dart and _gitSwitcherPlan in widgetbook/folders/sync.dart keep main@origin untracked without an ancestry class; the bridge sends a class when both targets are single commits — deferred by Story 14.18: kept because the Track fix-it test needs the unclassified shape; give that test its own fixture and classify the rest. (Criterion 7.)
- Today no Dart test reaches an archive; real-worker Dart tests build their repository with `initRepo` or `git init`. The generator does not set `debug.operation-timestamp`, and its tar headers record file times.
- Decision: 2026-12-02 — a Dart test reaches the archive through a helper that unpacks it with the system `tar`; no new dependency and no FFI verb. The new fixture is a plain `.tar`, because macOS `tar` reads `.tar.zst` only through an external `zstd` program.
- Decision: 2026-12-02 — `FakeRemoteSync` plans nothing itself; its case compares the push answers tests feed it with the real worker's plans, and its cancel rule with `RepoRemoteSync`.
- Decision: 2026-12-02 — the witness is the config stand-in's `configUnset` rule (its quoting rule is gone since 14.20).
