---
type: migration
title: "Zanshin: BMad v6 planning to the v7 ticket tree"
status: done
approved: 2026-12-01
created: 2026-12-01
---

# Zanshin: BMad v6 planning to the v7 ticket tree

This plan follows `migration-1.toml` of the method module (bmad-method 7.1.0). The `bmad` skill that
runs `bmad migrate` is not installed, so Claude follows the guide by hand. Nothing moves before Ralph
approves this plan. The only writes so far are the backup and this file.

## Starting point

- Branch `v7-migration`. Commit `84bb5af4` already removed everything finished in v6 (Epics 1–13,
  every story spec and story file, the epic context files, the closed ledger items). All of it is in
  the annotated tag `v6-final`: `git show v6-final:<path>`.
- Open work: Epic 8 with Story 8.1, and Epic 14 with Stories 14.1–14.24. All are `backlog`. No story
  is in progress or in review, so no story has to be finished in v6 first.
- No build records remain, so no `story-*-plan.md` is written. No retrospectives, no
  `action_items`, no 6.13 pre-release spec folders, no `stories.yaml` spec folders.

## Source folders

Read from `.v6-v7-migration-backup-20261201-1511/_bmad/config.toml`, because `bmad setup` already
removed the keys from `_bmad/config.toml`:

| Key | Value |
|---|---|
| `core.output_folder` | `_bmad-output` |
| `modules.bmm.planning_artifacts` | `_bmad-output/planning-artifacts` |
| `modules.bmm.implementation_artifacts` | `_bmad-output/implementation-artifacts` |
| `core.project_name` | `Zanshin` |

## Backup

`.v6-v7-migration-backup-20261201-1511/` (made by `bmad setup`, holds `_bmad/`). Claude copied the
whole `_bmad-output/` into it: 605 files, `diff -rq` finds no difference. Its `.gitignore` holds `*`;
git sees no file in it.

## Questions

| Question | Answer | Reason |
|---|---|---|
| Planning content is `_bmad-output/planning-artifacts` (PRD, architecture, readiness report, `epics.md`, 18 research files and one mockup image); implementation content is `_bmad-output/implementation-artifacts` (`sprint-status.yaml`, `deferred-work.md`, `design/`, `design_system/`). Right, and none elsewhere? | Yes, none elsewhere (Ralph, 2026-12-01) | — |
| Workspace: should the planning files get their own git history or another repository? | No (Ralph, 2026-12-01) | — |
| Research files: move each into its own folder at the initiative's top level, as the guide says, or keep `research/` as one folder? | Keep `research/` (Ralph, 2026-12-01) | Docs, ADRs and code comments cite `planning-artifacts/research/<file>`. With `research/` kept, every one of them is fixed later by one prefix change. The guide's layout would give 19 top-level folders and a different path per file. |
| `design-system-validation` exists in three rounds (2026-10-15, round 2, round 3). Archive the older two? | Keep all three (Ralph, 2026-12-01) | They are frozen research snapshots; nothing reads them. |

## Target layout

```
_bmad-output/
  initiative-zanshin/                     # planning-artifacts/, renamed with git mv
    initiative-zanshin.md                 # new: the envelope
    prd-zanshin/prd-zanshin.md            # prd.md
    architecture-zanshin/architecture-zanshin.md            # architecture.md
    implementation-readiness-report-2026-05-15/implementation-readiness-report-2026-05-15.md
    research/                             # unchanged, if the question above is answered so
    deferred-work.md                      # from implementation-artifacts/, unchanged
    tickets/
      tickets.toml                        # [[epic]] 8 and 14, in that order
      epic-build-output-wip/
        epic-build-output-wip.md
        tickets/tickets.toml              # [[entry]] 1 = Story 8.1
      epic-findings-of-the-code-review-of-2026-11-30/
        epic-findings-of-the-code-review-of-2026-11-30.md
        tickets/tickets.toml              # [[entry]] 1–24 = Stories 14.1–14.24
    archive-v6/
      epics.md                            # unchanged
      sprint-status.yaml                  # unchanged
  backlog/.gitkeep
  archive/.gitkeep
  migration-v6-v7/migration-v6-v7.md      # this file
  implementation-artifacts/design/        # stays (see "Left in place")
  implementation-artifacts/design_system/ # stays
  project-context.md                      # stays
```

The main files get `type`, `title` and `created` frontmatter where they lack it. Nothing else inside
a moved document changes, apart from the path rewrites below.

## The ticket tree

### Initiative envelope `initiative-zanshin.md`

- Title "Zanshin". Description and Outcome from the PRD's summary.
- Requirements: one `R<n> (FR-…): <the PRD's line>` per functional requirement of the PRD, 67 lines.
- Constraints: the PRD's constraints. `Done when` from the PRD's goals. `sources:` the PRD;
  `companions:` the architecture.
- Notes: `Decision: 2026-12-01 — Epics 1–13 delivered the requirements they covered and were removed
  before the migration; their stories and specs are in tag v6-final.`

### Initiative `tickets/tickets.toml`

| id | slug | covers | after |
|---|---|---|---|
| 8 | `epic-build-output-wip` | the `R` id of FR-BO-1 | — |
| 14 | `epic-findings-of-the-code-review-of-2026-11-30` | none (the code review is not in the PRD's coverage map) | — |

The ids keep the v6 epic numbers, so "14.3" stays "14.3".

### Epic 8 envelope and entry

- Envelope from the Epic 8 section: goal, outcome, the deferred release items as Boundaries. No
  `status` line (backlog).
- Entry 1, Story 8.1: `description` holds its intent and its full acceptance criteria (it has no
  build record); `verify` is one line from the criteria; `v6_key = "8-1-produce-an-unsigned-zanshin-app-for-local-development"`;
  `refine = true`.

### Epic 14 envelope and entries

- Envelope: Description and Outcome from the epic's opening; Requirements one `R<n> (report §…)` line
  per finding group of `technical-code-review-2026-11-30.md` that a story owns; Constraints the
  "House rules for this epic"; Notes one `Decision:` line each for 14.a–14.o, with its date;
  `sources:` the code review report. No `status` line (backlog).
- Entries 1–24 = Stories 14.1–14.24, in that order, `id` = the story number.
  - `description`: the motivation in one or two sentences, then the story's Scope, Non-goals and
    Witnesses in full, because no build record holds them.
  - `verify`: one line from its Witnesses.
  - `covers`: the epic `R` ids of the findings it owns.
  - `after`: from its "Depends on" line and the `needs` notes in `sprint-status.yaml`.
  - `risk = "high"` for 14.3 (holds the one finding rated high); otherwise `low` unless the text says more.
  - `hitl = true` where a person does part of the work (one item waits on Ralph's go after a design
    round: 14.4, 14.17, 14.18, 14.20); otherwise `false`. (Corrected during the run: the draft named
    14.3 instead of 14.4; 14.3 waits on no one.)
  - `after`: only the stories `sprint-status.yaml` names as "Braucht" (14.10, 14.11, 14.13, 14.14,
    14.15, 14.24); the rest of the epic's sequencing is the table order and a Notes line.
  - `refine = true` for every entry: Epic 14 writes full acceptance criteria per story when it is
    scheduled.
  - `v6_key` = its `sprint-status.yaml` key.

### Statuses

Every story is `backlog` and has no build record: entry only, no plan. Story count in the archived
`sprint-status.yaml` without epic and retrospective keys: 25. Entries in the tree: 25.

## Left in place

| Path | Reason |
|---|---|
| `_bmad-output/project-context.md` | `bmad-project-context` offers to absorb it. |
| `_bmad-output/implementation-artifacts/design/` | Not recognized. The design-artifacts skill reads it. |
| `_bmad-output/implementation-artifacts/design_system/` | Not recognized. Tests, `gate_plan.rs` and the design-artifacts skill read it. |
| `_bmad-output/specs/` | Holds only an untracked `.DS_Store`; Claude removes the folder. |

## Path rewrites

Inside the store, live references to the moved files are rewritten: the PRD, the architecture,
the research files and the two epic envelopes. `archive-v6/` and the files left in place keep their
text. `project-context.md` stays unchanged and still names `planning-artifacts/` and `epics.md`
(8 places); it is on the list below.

Outside the store, nothing is edited. These files name `planning-artifacts/`, `epics.md`,
`sprint-status.yaml` or `deferred-work.md` and are Ralph's to update:

- Agent and skill files: `.claude/skills/story-loop/SKILL.md` (29), `.claude/agents/story-builder.md`,
  `CLAUDE.md`.
- `_bmad-output/project-context.md` (8).
- Docs: `README.md`, `docs/adr/0002-…`, `docs/adr/0003-…`, `docs/ffi-abi.md`, `docs/graph-layout.md`,
  `docs/rust-error-codes.md`, `docs/perf/glass-profile-2026-11-02.md`, `docs/superpowers/` (3 files).
- Code comments in `app/`, `packages/`, `crates/`, `scripts/`, `deny.toml` (about 40 files). None of
  them reads a file; they cite story numbers and paths.
- `crates/xtask/src/tasks/gate_plan.rs`: its test classifies the path string
  `implementation-artifacts/sprint-status.yaml`; the rule `_bmad-output/` → planning still holds.

## Configuration

- `_bmad/custom/config.user.toml` gets `[core] active_initiative = "initiative-zanshin"`. That file
  is gitignored, so the setting is personal to this checkout.
- `_bmad/custom/bmad-agent-po.toml` does not exist; the v6 cleanup has nothing to drop.
- `planning_artifacts` and `implementation_artifacts` are already gone from `_bmad/config.toml`.
- No store config: the repo store needs none.

## Commits

One commit per step after approval (documents, ticket tree, path rewrites, configuration and
cleanup), each naming its step. The backup is never staged. Nothing is pushed.

## Checklist

| # | Item | Result |
|---|---|---|
| 1 | Every source file is under the initiative, `backlog/`, `archive/`, or listed as left in place | Pass. All 600 backed-up files (`.DS_Store` aside) are at their old or new path. `specs/` held only an untracked `.DS_Store` and was removed. |
| 2 | Moved document folders keep name and files; main file per folder; `backlog/`, `archive/` exist | Pass. PRD, architecture and readiness report each have a main file named after their folder; `research/` stays one folder (answer 3). `backlog/` and `archive/` hold a `.gitkeep`. |
| 3 | Dated or numbered versions all present | Pass. The three `design-system-validation` rounds are kept (answer 4). |
| 4 | `tickets.py status` exits 0; story counts match | Pass. Exit 0. 25 entries (Epic 8: 1, Epic 14: 24) = 25 story keys in the archived `sprint-status.yaml`, all backlog. |
| 5 | Every story is one entry, build records one plan, no epic story files | Pass. 25 entries, no build records left, so no plans; no story files written. |
| 6 | Every plan has a build type and a mapped status | Not applicable: no plans. |
| 7 | Every `covers` id resolves; every PRD requirement has an entry | Partly. Every `covers` id resolves (`tickets.py` checks it). The PRD has 72 functional requirements (with the a/b/c splits); only R67 (FR-BO-1, Epic 8) has an entry. The other 71 were covered by Epics 1–7 and 9–13, removed on purpose before the migration (tag `v6-final`). Epic 14's `covers` at initiative level is empty: the code review is not in the PRD's coverage map. |
| 8 | No pre-release spec folder remains | Pass. There were none. |
| 9 | Every live path resolves | Pass for what the migration moved. Dead paths in live files: 9 point at story specs and context files removed by the cleanup commit `84bb5af4` (in tag `v6-final`); 1, `design/splash-flutter-screenshot.png` in `deferred-work.md`, was already missing in `v6-final`. 3 hits were false positives of the check (file names with spaces: `design/JJ Desktop Client*.html` exist). |
| 10 | `config.user.toml` names the active initiative; `output_folder` resolves | Pass. `tickets.py status` without a folder finds `initiative-zanshin`. |
| 11 | Module config keys inside the planning folder point to the new location | Pass. None lies inside it; `design_system` stays in `implementation-artifacts/`, which stays. |
| 12 | Store under git as answered; no file tracked twice | Pass. One repository, no workspace. |
| 13 | Backup holds every file; no commit includes it | Pass. `diff -rq` was clean before the run; no commit touches `.v6-v7-migration-backup-*`. |
| 14 | The plan records questions, answers, backup and results | Pass. |

## Commits

`git log v6-final..v7-migration`: the cleanup (`84bb5af4`), the approved plan (`0b221bcb`), step 7
(`61e22585`), step 8 (`21b4a805`), step 13 (`4c1757c7`), step 14 (`332d068a`), and this record.
History follows the moved files: `git log --follow` on the PRD reaches the first commit.
