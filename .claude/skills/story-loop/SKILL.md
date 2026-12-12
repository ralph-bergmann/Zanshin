---
name: story-loop
description: Use when Ralph asks to work through one or more Zanshin stories unattended with bmad-build-auto — e.g. "/story-loop 14.3 14.18", "arbeite die Stories … ab", "lass die nächsten Stories laufen".
argument-hint: "<story ref> [<story ref> …]"
---

# Story loop

You orchestrate; `story-builder` subagents implement. The stories are entries of the BMad v7 ticket tree
(`_bmad-output/initiative-zanshin/`), named by their ref `<epic id>.<entry id>`, e.g. `14.3`. A story
that still needs refining is refined with Sofia in the preflight, while Ralph is there to approve its
criteria; after that the loop runs unattended.

Each story gets one story run and **at most one closing run** that works off the findings the story
run deferred. A run whose plan ends with `followup_review_recommended: true` gets **follow-up review
passes** until that flag is `false` (at most two per plan). **The full quality gate runs once, at the end
of the loop** (Ralph, 2026-10-20): every run inside the loop verifies with targeted checks only (the gate
rule below), and a red final gate gets fix-up runs. Stories are marked `done` only after that gate is
green (Ralph, 2026-12-01). You edit only bookkeeping (plan frontmatter, notes on tickets), never code.

There is no ledger (Ralph, 2026-12-01; the v6 `deferred-work.md` is in tag `v6-final`). A deferred finding
either goes to a closing run, onto a later ticket as a note (`tickets.py note`), or into the final report
for Ralph. A new ticket is made only when Ralph asks for one.

**Tools.** `T` below stands for `uv run _bmad/method/scripts/tickets.py --project-root "$PWD"`; it prints one
JSON object. `T find <ref>` gives the ticket's row: `status`, `refine`, `refined`, `after`, `hitl`,
`title`, `notes`, and `plan`, the absolute path of its plan (where build-auto writes it; it may not
exist yet). `T status` lists the tree; `T mark <ref> <status>` sets a status in the plan;
`T note <ref> "<text>"` appends a note to a ticket no build has started.

**Plans.** A story run's plan is the `plan` path `T find` gives, in the story's epic folder; a closing run
or a fix-up run has no ticket, so build-auto writes `_bmad-output/initiative-zanshin/plan-<slug>.md`; take
that path from the run's report. A plan's frontmatter holds `status` (`built` when the run finished),
`followup_review_recommended`, `deferred:` (a list of findings with `summary`, `evidence`, `location`,
`severity`), `warnings:` (machine-readable flags such as `oversized` or `multiple-goals`), and the plan body
ends with `## Auto Run Result`. Build-auto never edits ticket or epic files; the one write it may make to
another ticket is `tickets.py note` on a later ticket of the same epic that no build has started.

## Preflight (once, while Ralph is still there)

1. `bmad-method:bmad-build-auto` and `bmad-method:bmad-agent-po` (plugin `bmad-method@bmad`) are in this
   session's available-skills list. `story-builder` invokes the first by that exact name; the preflight
   uses the second. If one is missing or named differently, stop and tell Ralph.
2. The project's BMad install matches the plugin: run the build-auto skill's render command once, output to
   the scratchpad — `uv run --no-cache _bmad/scripts/render_skill.py --project-root "$PWD" --skill <the loaded
   bmad-build-auto skill's folder> --require-version 2` (copy the command from that skill's `SKILL.md` if it
   changed). A non-zero exit, or a halt over `--require-version`, means `_bmad/` is out of date: stop and
   tell Ralph that BMad setup must run first. Every story run would block on it otherwise.
3. `git status --short` is empty and the branch is `main`.
4. The story refs come from the arguments, in that order. None given → read `_bmad-output/next-stories.md`
   (the order Ralph wants, grouped in blocks; a ticked box is done), propose the next unticked stories from
   the top whose "Braucht" stories are done, and ask Ralph which to run. A story the list does not name
   (a new ticket) → ask Ralph where it goes in the list, and add it there in the preflight commit.
5. Check each story with `T find <ref>`:
   - a non-zero exit → tell Ralph the ref is unknown; drop it.
   - `status` `done` or `dropped` → tell Ralph; drop it.
   - `status` `blocked` → show Ralph `blocked_reason`; run it only if he says so, after clearing the block
     as the build-auto contract says: `T mark <ref> draft` to plan again (an intent gap that read the
     ticket wrongly, or a ticket changed since the halt); `T mark <ref> in-review` once the patch an
     intent-gap halt saved beside the plan is applied, when its reading was right; or the status Ralph
     names. Never `ready-for-dev`: it skips the plan and starts implementing.
   - an `after` id that is not done and not earlier in this loop's list → tell Ralph the story would start
     on a missing prerequisite; drop it unless he says otherwise.
   - `hitl: true` → its description names a step that needs Ralph (a design round, a decision). Ask him
     now whether that step is settled; if not, ask whether the story should run without that item (the
     story run then defers it) or wait.
6. **Refine with Sofia.** For each remaining story whose row has `refine: true` and `refined: false`, in
   loop order: invoke the skill `bmad-method:bmad-agent-po` in this session with `Refine story <ref>` and
   work through it with Ralph until he approves the criteria. Sofia pulls the entry into a story file and
   sets `refined: true` on approval. Ignore her invitation to start `bmad-build` in a fresh chat: the loop
   does that. After each story, check `T find <ref>`: `refined` is `true`, else drop the story and tell
   Ralph. Commit what Sofia wrote, if anything is uncommitted (`--no-gpg-sign`, the Co-Authored-By line
   naming this session's model, message `chore(tickets): refine Story <ref>`): build-auto halts on a dirty
   tree.
   A criterion that changes an epic or ticket file (a constraint's wording, another ticket's text) cannot
   be met by the story run: build-auto never edits ticket files. Settle each with Ralph now: write it in
   the refine commit, or, when it may only stand once the story has landed, record its exact text in the
   story's Notes as "applied by the story loop after the gate"; the loop end applies it.
7. Tell Ralph the final list and that the loop now runs without him.

From here on, never ask Ralph anything; collect questions for the final report.

## Per story

1. **Story run.** Dispatch `story-builder` (`run_in_background: false`) with the story-run prompt below.
   Never pass `model` or `effort` to any `story-builder` dispatch: it inherits this session's model and
   effort. A dispatch may still come back as a background run (seen 2026-12-01): then wait for its
   completion notification and go on from there; this is not a problem to report.
2. **Check the result** — the report is a claim, not proof. Read the plan at `T find <ref>`'s `plan` path
   (check the file exists), its frontmatter `status`, and `git status --short`.
   - `built` and clean tree → step 3. A red targeted check in its verification notes goes into the final
     report; it does not stop the loop (the final gate catches it).
   - Witness entries (the witness rule below): the plan's verification notes list, for each change of
     behaviour, the test and the failure seen without the change, or say in one line that the run changed
     no behaviour. A missing list, or a change of behaviour without an entry, goes into the final report;
     it does not stop the loop.
   - `warnings:` in the plan's frontmatter → each goes into the final report with the story; it does not
     stop the loop.
   - The plan's `## Boundaries & Constraints` repeat the gate rule (and, for a story or closing run, the
     witness rule): the build-auto team override `_bmad/custom/bmad-build-auto.toml` asks for that, because
     the implementation subagent reads only the plan. A rule missing there goes into the final report.
   - No final report, or the plan is still `draft` / `ready-for-dev` / `in-progress` / `in-review` (rate
     limit, cut-off) → dispatch a fresh `story-builder` whose whole intent is the plan's absolute path;
     build-auto resumes it. At most two resumes, then treat it as blocked.
   - `blocked` with `finalization left repository dirty`, the run's code committed and its plan file the only
     uncommitted file → a refused plan commit (Ralph, 2026-12-12). Check the plan and the code as for `built`.
     Both fine → set the plan to `built` in the frontmatter and under `## Auto Run Result`, remove the blocking
     note there, commit the plan as in step 5, go on as for `built`, and name it in the final report. Anything
     else a run was refused goes to Ralph: never do it for the run.
   - any other `blocked` (also an intent-gap halt, which saves a patch beside the plan) → no closing run. Continue
     with the next story unless a later story in the list has this one in its `after`; then stop the loop
     and go to the loop end.
3. **Follow-up review** — only when the plan's frontmatter has `followup_review_recommended: true`.
   Dispatch `story-builder` with the follow-up prompt below; build-auto routes a `built` plan to a fresh
   review pass, which sets the flag again (on a follow-up pass `true` only if it patched a `high`). Check
   the result as in step 2 (status back at `built`, clean tree). Repeat while the flag is `true`, at most
   two passes per plan; still `true` after the second → the named risk goes into the final report.
   Findings a pass adds to `deferred:` are collected in step 4 like the story run's.
4. **Collect** the plan's `deferred:` items without a `resolved:` field. An item a run wrote outside
   build-auto's review step (one the story-run prompt asks for) can be a plain string instead of a map; when
   you sort one, rewrite it as a map with the string as its `summary`, so it can carry `resolved:`.
5. **Sort** each item into the first bucket that fits, in this order:
   - **record** — the item says it is a record only, or nothing is to be done. No action.
   - **covered** — a later ticket that is not done yet already names this same fix in its description or
     notes (`T find <its ref>`). Partial overlap does not count. Note that ticket; nothing else to do.
   - **closing run** — all of these hold:
     - it names a concrete defect, gap or missing test in this repo's code, tests or docs;
     - it asks for no product or scope decision: no "decision for Ralph", no options to choose between,
       no conditional follow-up ("if the gate time bites"), no API change to agree on. Exception (Ralph,
       2026-10-23): a decision that is only "behave like the jj CLI or not?" is decided — like the CLI —
       so such an item qualifies; its closing-run entry says "Decided (Ralph, 2026-10-23): behave like
       the CLI.";
     - it can be fixed and verified unattended — no manual check at a running app, no Ralph's real repo,
       no hardware;
     - its fix touches no agent-context or planning file (CLAUDE.md, AGENTS.md, `project-context.md`,
       ADRs, anything under `_bmad-output/initiative-zanshin/` except plans).

     A severity marked `(unverified)` does not disqualify an item.
   - **handed on** — it names a later ticket that is not done yet as the one to fix or settle it, and
     that ticket's part is more than a decision or a manual check by Ralph. Run `T note <that ref>
     "<summary> — deferred by Story <ref>: <evidence in one line>"`. `note` refuses a ticket whose build
     has started (it has a status): then the item goes to Ralph. A manual check or a decision for Ralph
     the item also asks for goes on Ralph's list.
   - **for Ralph** — everything else, with a one-phrase reason.

   Mark every sorted item in the plan's `deferred:` list with `resolved: >-` `<date> — <bucket>: <one
   line>` for record, covered and handed on; leave closing-run and for-Ralph items unresolved for now.
   Commit the plan and any notes (`--no-gpg-sign`, the Co-Authored-By line naming this session's model,
   message `chore(tickets): sort Story <ref> deferrals`): build-auto halts on a dirty tree.
6. **Closing run** — only when step 5 put at least one item in the closing-run bucket. Dispatch
   `story-builder` with the closing-run prompt below. Never a closing run of a closing run.
7. **Close the books** — only after a closing run. Read its plan (the path from its report; check the file
   exists) and its `## Auto Run Result`, which lists every item's outcome. In the story's plan, give each
   item `resolved: >-` `<date> — fixed (<closing plan slug>, commit <hash>): <one line>`, or `rejected`
   with the reason and no commit. An item the closing run deferred stays unresolved; it goes to Ralph.
   Commit as in step 5, message `chore(tickets): close Story <ref> deferrals`.
7a. **Follow-up review of the closing run** — as step 3, for the closing run's plan. Findings these passes
   defer get no closing run; they go to Ralph.
8. Next story.

## Loop end: the one full gate

After the last story (also when the loop stopped early on a blocked story, as long as some run committed
code):

1. **Run `cargo make test`** from this session — in the background (a full run takes longer than one
   foreground command), waiting for it with a Monitor; never from a subagent. Log to the scratchpad. It runs
   every step the loop's changes need, ending with the coverage ratchet.
2. **Green** → for every story of this loop whose plan is `built`: `T mark <ref> done`, and tick its box in
   `_bmad-output/next-stories.md` (`- [x]`). A design-round item at the top of that file that a story
   settled gets ticked too. A text a story's Notes mark "applied by the story loop after the gate" goes
   into its epic or ticket file now. If `coverage-baseline.txt` changed (the ratchet raises it), stage it
   too. Commit: `chore(tickets): Stories <refs> done`. Done.
3. **Red** → dispatch `story-builder` with the fix-up prompt below, quoting the failing steps and their
   error lines from the log (not the whole log). Check its result as in step 2 of "Per story", then rerun
   the gate (step 1). At most two fix-up runs; still red → stop, leave the stories at `built`, and the
   failures with the stories that likely caused them go to the top of Ralph's list.

## Gate rule (goes into every prompt the loop sends, except the fix-up prompt)

```text
Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`,
`cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This
overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this
run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or
`--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run
`--test it <module>::` to select one former test file) for every touched crate and its dependents'
affected tests, `cargo clippy -p <crate>
--all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema
changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a
jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each
touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for
`packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test
that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for
`app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on
every finding.
Coverage is not measured here: still add the tests a new or changed line needs. Record every
check you ran and its outcome under the plan's verification notes.
```

## Witness rule (goes into the story-run and closing-run prompts, before the gate rule)

```text
Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour
gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then
make the change. Where a test comes after its change, take the change back for one run of that test and put
it back. The test runs at the level of the defect: a widget test taps or types into the control and reads
the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with
arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in
for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests
under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no
behaviour (a refactoring, comments, documents) says so there in one line.
```

## Prompts

Never put a plan's path into a closing-run prompt: build-auto would treat it as the plan to resume and
start a follow-up review of the finished story instead. The follow-up prompt and a resume are the places
where that is wanted. Quote the items in full instead, rewriting self-references ("this plan", "this
story") and plan paths as "Story <ref>'s plan" / "Story <ref>".

Every prompt below except the fix-up prompt ends with the gate rule above, verbatim. The story-run and
closing-run prompts carry the witness rule right before it, verbatim.

**Story run:**

```text
ticket <ref>

Story <ref> — <title>. Read _bmad-output/project-context.md (the canonical rules) besides what the ticket
and its epic file give you.

Where the ticket or its epic file says "the ledger", there is none any more: record a finding that does not
reproduce in `## Auto Run Result` with its reason, and a defect or result for later in the plan's `deferred:`
list, as a map with `summary`, and `evidence` where there is one. Matching the jj CLI's observable behavior is never a decision for Ralph (Ralph, 2026-10-23): do it.
Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/`
only; publishing to claude.ai (design-artifacts A and B) is Ralph's, after the loop (Ralph, 2026-12-02).
```

**Closing run:**

```text
Closing run for Story <ref>: work off exactly these items that Story <ref>'s run deferred, nothing else. This
is not a ticket from the tree: it is new work with its own plan; Story <ref>'s finished plan is not to be
resumed or reviewed.

1. <summary>
   Location: <location, all of them>
   Severity: <severity>
   Evidence: <evidence, in full>
2. …

For each item: verify it against the current code first. Fix it if it is real; reject it with the reason if it
is false or not worth the added complexity. Defer it only when the fix needs a product decision from Ralph.
Design-system changes go to the repo files only; publishing to claude.ai is Ralph's, after the loop (Ralph,
2026-12-02). Matching the jj CLI's observable behavior is never a decision for Ralph (Ralph, 2026-10-23): do it. Change
Story <ref>'s code only as far as an item needs. Under `## Auto Run Result`, list every item by its number
with its outcome: fixed (commit hash), rejected (reason) or deferred (what Ralph must decide).
```

**Follow-up review:**

```text
<the plan's absolute path>

Follow-up review pass of Story <ref>'s finished plan (or: of the closing run of Story <ref>).

Read the plan's "Witnesses" entries against the tests they name: a test that cannot fail on the change it is
listed for, or a change of behaviour with no entry, is a finding of this pass.
```

**Fix-up run** (after a red final gate; this run DOES run the full gate):

```text
Fix-up run after the story loop <refs>: make `cargo make test` green, nothing else. This is not a ticket
from the tree: it is new work with its own plan; no story's finished plan is to be resumed or reviewed.

Failing gate steps (from the loop's final `cargo make test`):
1. <step name>: <the error lines, in full>
   Likely from: Story <ref> (<why>)
2. …

Fix each failure at its cause. A coverage regression is fixed by adding tests, never by lowering
coverage-baseline.txt or adding an exclude_prefix. Change only what a failure needs. Finish with a green
`cargo make test` (commit a raised coverage-baseline.txt with the fix). Under `## Auto Run Result`, list
every failure by its number with what fixed it (commit hash), or why it is still red.
```

## Final report

One block per story: final status (`done`, `built`, `blocked`) and commits; deferred items counted as
fixed / rejected / record / covered (with the ticket) / handed on (with the ticket) / for Ralph; follow-up
review passes run (per plan) and their patched counts; a `followup_review_recommended: true` still set
after the second pass, with its named risk; changes of behaviour without a witness entry; the plan's
`warnings:`. Then the final
gate: green or red, its duration, the fix-up runs it needed and their commits, and a raised coverage
baseline. Then one list of everything waiting for Ralph across all stories — the for-Ralph items with their
reasons and the plan they sit in, notes `T note` refused, closing-run deferrals, `hitl` items a story
deferred, blocked conditions, and a design-system publish when a run changed the repo-kept design system —
merging items that ask Ralph for the same action. For each for-Ralph
item, say whether it could become a ticket; Ralph decides which do.
