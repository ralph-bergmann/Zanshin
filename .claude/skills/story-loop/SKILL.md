---
name: story-loop
description: Use when Ralph asks to work through one or more Zanshin stories unattended with bmad-build-auto — e.g. "/story-loop 14.3 14.18", "arbeite die Stories … ab", "lass die nächsten Stories laufen" — or asks for a check of finished stories in the running app, e.g. "App-Check", "klick die App noch mal durch".
argument-hint: "<story ref> [<story ref> …]"
---

# Story loop

You orchestrate; `story-builder` subagents implement. The stories are entries of the BMad v7 ticket tree
(`_bmad-output/initiative-zanshin/`), named by their ref `<epic id>.<entry id>`, e.g. `14.3`. A story that still needs
refining is refined with Sofia in the preflight, while Ralph is there to approve its criteria; after that the loop runs
unattended.

Each story gets one story run. **One closing run at the end of the loop** (Ralph, 2026-12-19) works off the findings
that all story runs deferred, together with what the visual check finds. Only a flaw that a later story would build on
gets its closing run earlier (step 6 of "Per story"). A run whose plan ends with
`followup_review_recommended: true` gets **follow-up review passes** until that flag is `false` (at most two per plan).
**The full quality gate runs once, at the end of the loop** (Ralph, 2026-10-20): every run inside the loop verifies with
targeted checks only, and a red final gate gets fix-up runs. Stories are marked `done` only after that gate is green
(Ralph, 2026-12-01). You edit only bookkeeping (plan frontmatter, notes on tickets), never code.

`run-rules.md` beside this file says what a run must do beyond BMad's own steps: targeted checks, witnesses, background
work, its own look at the UI, the findings of our two reviewers. Every prompt below names that file.

There is no ledger (Ralph, 2026-12-01; the v6 `deferred-work.md` is in tag `v6-final`). A deferred finding either goes
to a closing run, onto a later ticket as a note (`tickets.py note`), or into the final report for Ralph. A new ticket is
made only when Ralph asks for one.

**Tools.** `T` below stands for `uv run _bmad/method/scripts/tickets.py --project-root "$PWD"`; it prints one JSON
object. `T find <ref>` gives the ticket's row: `status`, `refine`, `refined`, `after`, `hitl`, `title`, `notes`, and
`plan`, the absolute path of its plan (where build-auto writes it; it may not exist yet). `T status` lists the tree;
`T mark <ref> <status>` sets a status in the plan; `T note <ref> "<text>"` appends a note to a ticket no build has
started.

**Plans.** A story run's plan is the `plan` path `T find` gives. A closing run or a fix-up run has no ticket, so
build-auto writes `_bmad-output/initiative-zanshin/plan-<slug>.md`. Take that path from the run's report or, without a
report, take the newest `plan-*.md` there that was written after the dispatch. `warnings:` in a plan's frontmatter holds
machine-readable flags such as `multiple-goals`.

## Preflight (once, while Ralph is still there)

1. `bmad-method:bmad-build-auto` and `bmad-method:bmad-agent-po` (plugin `bmad-method@bmad`) are in this session's
   available-skills list. `story-builder` invokes the first by that exact name; the preflight uses the second. If one is
   missing or named differently, stop and tell Ralph. Then read BMad's contract, `references/unattended.md` in the
   folder of the same plugin's skill `bmad-agent-dev`. It describes how a run behaves: states, blocked runs, result
   files. This file describes how Zanshin works: branch, order, checkpoints, follow-up reviews, runs that were cut off,
   closing run, visual check, gate, report. Where the two differ, this file wins.
2. Our settings reach the runs. `<skills>` is the folder that holds the loaded bmad-method skills:

   ```bash
   python3 -I .claude/skills/story-loop/check_settings.py "$PWD" <skills>
   ```

   Exit 0 → go on. Anything else → stop before the first story and tell Ralph. Each line after the version names a
   setting that a run would not get. If one of BMad's scripts fails, `_bmad/` is out of date, and BMad setup must run
   first.

   **Last compared with BMad 7.2.1.** If the script prints a newer version, compare the files this loop builds on with
   those of the old version in the plugin cache: the contract, all of `bmad-build-auto`, and `references/ticket.md`,
   `references/validate.md` and `references/validate-checks.md` of `bmad-agent-po`. Adapt the loop together with Ralph,
   then raise the number here. If the old version is gone from the cache, read the new files in full.
3. `git status --short` is empty and the branch is `main`. Note the catalogue processes that run already:
   `pgrep -fl widgetbook/main.dart`. They are Ralph's.
4. The story refs come from the arguments, in that order. None given → read `_bmad-output/next-stories.md` (the order
   Ralph wants, grouped in blocks; a ticked box is done), propose the next unticked stories from the top whose "Braucht"
   stories are done, and ask Ralph which to run. A story the list does not name (a new ticket) → ask Ralph where it goes
   in the list, and add it there in the preflight commit.
5. Check each story with `T find <ref>`:
   - a non-zero exit → tell Ralph the ref is unknown; drop it.
   - `status` `done` or `dropped` → tell Ralph; drop it.
   - `status` `blocked` → show Ralph `blocked_reason`; run it only if he says so, after clearing the block as the
     contract says under "Blocked runs". Never clear it with `ready-for-dev` or `in-progress`: both skip the plan and
     start implementing.
   - any other `status` that is not empty → a run of an earlier loop began this story. Show Ralph its plan. If he wants
     the story finished, the loop starts it as step 2 of "Per story" says for that status.
   - an `after` id that is not done and not earlier in this loop's list → tell Ralph the story would start on a missing
     prerequisite; drop it unless he says otherwise.
   - `hitl: true` → its description names a step that needs Ralph (a design round, a decision). Ask him now whether that
     step is settled; if not, ask whether the story should wait or run without that item. The run does not know `hitl`,
     so in the second case tell it through the ticket: `T note <ref> "Without <item>: defer it for Ralph."`
   - `plan_checkpoint: true` → the story must be refined in step 6 at the latest. Ralph's approval there is the approval
     BMad asks for.
   - `done_checkpoint: true` → the story is the last one of this loop. Tell Ralph which stories then have to wait.
6. **Refine with Sofia.** For each remaining story with `refined: false` and with `refine: true` or
   `plan_checkpoint: true`, in loop order: invoke the skill `bmad-method:bmad-agent-po` in this session with
   `Refine story <ref>` and work through it with Ralph until he approves the criteria. Sofia checks her draft with our
   questions (`_bmad/custom/bmad-agent-po.toml`) before he sees it, pulls the entry into a story file and sets
   `refined: true` on approval. Ignore her invitation to start `bmad-build` in a fresh chat: the loop does that. After
   each story, check `T find <ref>`: `refined` is `true`, else drop the story and tell Ralph.

   A story that needs no refining gets the check with our questions too: invoke Sofia with
   `Validate ticket <ref>, section Ticket`, and settle her findings with Ralph.

   When Ralph splits a story, the new ticket gets a place in `_bmad-output/next-stories.md` and, if he wants it now, in
   this loop, behind every ticket in its `after`.

   A criterion that changes an epic or ticket file (a constraint's wording, another ticket's text) cannot be met by the
   story run: build-auto never edits ticket files. Settle each with Ralph now. Write it now, or, when it becomes true
   only once the story has landed, record its exact text in the story's Notes as "applied by the story loop after the
   gate"; the loop end applies it.

   Then commit everything the preflight changed: tickets, plans, `next-stories.md` (`--no-gpg-sign`, the Co-Authored-By
   line naming this session's model, message `chore(tickets): refine Story <ref>`). build-auto halts on a dirty tree.
7. Tell Ralph the final list and that the loop now runs without him.

From here on, never ask Ralph anything; collect questions for the final report.

## Per story

1. **Story run.** Dispatch `story-builder` with the story-run prompt below. Never pass `model` or `effort` to any
   `story-builder` dispatch: it inherits this session's model and effort. Claude Code runs a dispatch in the
   background: wait for its completion notification and go on from there.

   A run has ended when its message names a final status, `built` or `blocked`. A message that only says what the run
   waits for is not its end: the run wakes up by itself, so wait for its report. If an hour brings neither a message nor
   a change in the repository, ask the run with `SendMessage`. A run was cut off when it ended with an error, or when
   its last message names neither a status nor what it waits for.

   While you wait, the Stop hook `coverage-gate-reminder.sh` may ask you for `cargo make test`, because it sees the
   run's uncommitted code and does not know the loop. Do not run the gate then and do not touch that code: the gate runs
   at the loop end. Go on waiting.
2. **Check the result** — the report is a claim, not proof. Read the plan (a story's is at `T find <ref>`'s `plan` path;
   check the file exists), its frontmatter `status`, and `git status --short`.

   Look at these four for every run. What is wrong here goes into the final report; it does not stop the loop:
   - `context:` in the plan's frontmatter names `.claude/skills/story-loop/run-rules.md`, because the implementation
     subagent reads only the plan and the files listed there.
   - No check under the plan's `## Verification` is red. "Witnesses" there lists, for each change of behaviour, the test
     and the failure seen without the change, or one line says that the run changed no behaviour.
   - `warnings:` in the plan's frontmatter is empty. Two are no fault: `oversized`, because the report gives the story's
     size, and `multiple-goals` in a closing or fix-up run, because its prompt lists several items.
   - `pgrep -fl widgetbook/main.dart` shows no process that the preflight did not see. Stop a new one only if the run's
     report names its process id as its own. Otherwise leave it, because it may be Ralph's.

   **A run that was cut off** (a rate limit, for example) gets a message before a new run replaces it (Ralph,
   2026-12-19): it still knows its work, and a new one reads everything again. Send it with `SendMessage`, once for each
   dispatch: "You were cut off. Go on from where you stopped, and give your report when you have a final status." Leave
   uncommitted changes alone: the run goes on from them. If the message cannot be delivered, or the run is cut off
   again, go on by the plan's status.

   The plan's status says what comes next:
   - `built` and clean tree → step 3.
   - `built`, but the tree is not clean → the run was cut off before its commit. Dispatch the follow-up prompt: the pass
     reviews what is there and commits it. It counts as one of the two passes of step 3.
   - `draft`, `ready-for-dev`, `in-progress` or `in-review` → the run was cut off in its work. Dispatch a fresh
     `story-builder` with the resume prompt below. After two such dispatches, mark the story blocked
     (`T mark <ref> blocked --blocked "cut off again and again"`, in a plan without a ticket `status: blocked`) and go
     on as for `blocked`.
   - no plan, and no `bmad-build-auto-result-*.md` of this run in `_bmad-output/initiative-zanshin/` either → the run
     was cut off before its plan. Send its first prompt again, once. (A run that halts before its plan writes such a
     file with its status.)
   - `blocked` with `finalization left repository dirty`, the run's code committed and its plan file the only
     uncommitted file → a refused plan commit (Ralph, 2026-12-12). Check the plan as for `built`, and that its commits
     exist. Both fine → set `status: built` and delete `blocked_at` and `blocked_reason` in the frontmatter, set
     `Status: built` and delete the blocking condition under `## Auto Run Result`, commit the plan as in step 5, go on
     as for `built`, and name it in the final report. If the permission check refused the run anything else, do not do
     it yourself: put it on Ralph's list.
   - any other `blocked` → its deferred items go to Ralph. What the run committed stays. Code that it left uncommitted
     goes into a `.patch` beside the plan, as BMad does it for an intent gap: save it, name the patch under the plan's
     `## Auto Run Result`, and take the code out of the tree. Commit plan and patch (message
     `chore(tickets): Story <ref> is blocked`), because a run with a new prompt halts on a dirty tree. If a later story
     in the list has the blocked story in its `after`, stop the loop now and go to the loop end. Otherwise go on with
     the next story.
3. **Follow-up review** — only when the plan's frontmatter has `followup_review_recommended: true`. Dispatch
   `story-builder` with the follow-up prompt below; build-auto routes a `built` plan to a fresh review pass, which works
   the flag out anew: it is `true` then only if the pass patched a `high`. Check the result as in step 2 (status back at
   `built`, clean tree). Repeat while the flag is `true`, at most two passes per plan; still `true` after the second →
   the named risk goes into the final report. Findings a pass adds to `deferred:` are collected in step 4 like the story
   run's.
4. **Collect** the plan's `deferred:` items without a `resolved:` field. An item a run wrote outside build-auto's review
   step can be a plain string instead of a map; when you sort one, rewrite it as a map with the string as its `summary`,
   so it can carry `resolved:`. Give an item without a `severity` one, by BMad's scale: `high` (intolerable), `medium`
   (tolerable), `low` (cosmetic or negligible).
5. **Sort** each item into the first bucket that fits, in this order:
   - **record** — the item says it is a record only, or nothing is to be done. No action.
   - **covered** — a later ticket that is not done yet already names this same fix in its description or notes. Search
     the tickets for the file and the symbol, and read a hit with `T find <its ref>`. Partial overlap does not count.
     Name that ticket in `resolved:`; nothing else to do.
   - **design system code** (Ralph, 2026-12-19) — it is `low`, and every file its fix changes is sample code of the
     design system, which the app does not run: a file that is not `.md` below `components/` or `ui_kits/` in
     `_bmad-output/implementation-artifacts/design_system/`, its `_ds_bundle.js`, or the render checks of the skill
     `design-artifacts`. It goes as a note, with the command under "handed on", to the first story in
     `_bmad-output/next-stories.md` whose title in `T find` carries `[DS]` and whose `status` is empty. There is none →
     the item goes to Ralph.
   - **closing run** — all of these hold:
     - it names a concrete defect, gap or missing test in this repo's code, tests or docs. A finding of our reviewers
       `project-rules` and `design-and-wording` that names its rule and its fix is one;
     - it asks for no product or scope decision: no "decision for Ralph", no options to choose between, no conditional
       follow-up ("if the gate time bites"), no API change that the item leaves open, no two written rules that
       contradict each other. Exception (Ralph, 2026-10-23): a decision that is only "behave like the jj CLI or not?" is
       decided — like the CLI — so such an item qualifies; its closing-run entry says "Decided (Ralph, 2026-10-23):
       behave like the CLI.";
     - its fix changes nothing that the story says must stay as it is ("Invariants & Boundaries"). In Story 14.137 a
       closing run did, and nobody noticed;
     - it can be fixed and verified unattended. A look in the catalogue is fine. A look at the whole running app, at
       Ralph's real repo or on other hardware is not;
     - its fix touches no agent-context or planning file (CLAUDE.md, AGENTS.md, `project-context.md`, ADRs, anything
       under `_bmad-output/initiative-zanshin/` except plans).

     A severity marked `(unverified)` does not disqualify an item.
   - **handed on** — it names a later ticket that is not done yet as the one to fix or settle it, and that ticket has
     work to do on it. Run `T note <that ref> "<summary> — deferred by Story <ref>: <evidence in one line>"`. `note`
     refuses a ticket whose build has started (it has a status): then the item goes to Ralph. If the item also asks
     Ralph for a manual check or a decision, that part goes on his list. If nothing else is left of it, it is for Ralph.
   - **for Ralph** — everything else, with a one-phrase reason. Where two written rules contradict each other, name both
     places.

   In the plan's `deferred:` list, give the items in record, covered, design system code and handed on the field
   `resolved: >-` `<date> — <bucket>: <one line>`. Items for the closing run and for Ralph get none yet. Commit the plan
   and any notes (`--no-gpg-sign`, the Co-Authored-By line naming this session's model, message
   `chore(tickets): sort Story <ref> deferrals`): build-auto halts on a dirty tree.
6. **Items that cannot wait.** The items for the closing run wait for the end of the loop. The exception is an item that
   is `medium` or `high` and whose file or symbol the ticket of a later story in this loop names: that story would build
   on the flaw. Work off these items, and only these, now, as step 3 of "Loop end" says, but without "Look again": the
   visual check at the loop end covers this run too.
7. Next story.

## Loop end

After the last story, also when the loop stopped early. If no run committed anything but plans and tickets, write only
the report.

1. **Visual check.** Collect the use cases that the runs list under `## Auto Run Result`. If no run changed something
   the user can see, there is no visual check, and the report says so. If a run did and lists no use case, the report
   says that nobody has looked at it yet.

   Otherwise start the catalogue, take a picture of each use case in light and in dark as `run-rules.md` says under
   "Visual check", and stop it again. Look at every picture yourself and compare it with the card of its component: you
   did not write this code, and a later story may have changed the same place. A "visual check not done" of a run stays
   open until you have seen the place. A picture that is still old after a `hot_reload` goes to Ralph as not checked,
   never as passed.

   Where a picture differs from the card or breaks a rule, the place becomes an item of the closing run. Give it a
   severity by BMad's scale. Every question of taste goes to Ralph, and so does what shows only in the whole app.
2. **Asked and proven** (Ralph, 2026-12-19). Ralph no longer reads all the code, and a story that changes only code has
   no picture to show. For each story whose plan is `built`, dispatch a `general-purpose` agent with the proof prompt
   below, all in one message. Each one returns a table of what the story asked for and what proves it.

   Look yourself at every row marked `anders gebaut`, `kein Beleg` or `teilweise`, in the code and in the test. If the
   row is right, it becomes an item: give it a severity by BMad's scale and sort it as in step 5 of "Per story". If it
   is wrong, correct it. What Ralph decided to build differently is no item: the table names the decision. A row
   `nur mit dem Auge` is settled by a picture of step 1, or it goes to Ralph.
3. **The closing run** — only when a story still has items for it or the steps above found some. It is one run for
   all of them. Dispatch `story-builder` with the closing-run prompt below, and check its result as in step 2 of "Per
   story". There is never a closing run of a closing run: what it puts into its own `deferred:` goes to Ralph. If it is
   blocked, all its items go to Ralph, and the loop goes on with the gate: the stories themselves are finished.

   After a closing run that ended `built`:
   - **Close the books.** Its `## Auto Run Result` lists every item's outcome. In the story's plan, give each item
     `resolved: >-` `<date> — fixed (<closing plan slug>, commit <hash>): <one line>`, or `rejected` with the reason and
     no commit. An item the closing run deferred stays unresolved; it goes to Ralph. The items of steps 1 and 2 are in
     no story's plan: the final report names their outcome. Commit as in step 5 of "Per story", message
     `chore(tickets): close the loop's deferrals`.
   - **Bring the tables of step 2 up to date.** Read the closing run's diff against them: which rows have their proof
     now, and which does the run's own change make untrue? A row it made untrue goes to Ralph.
   - **Follow-up review** as in step 3 of "Per story", for the closing run's plan. What these passes defer goes to
     Ralph.
   - **Look again** at the places from step 1 and at the use cases that the closing run lists, as in step 1. What is
     still wrong goes to Ralph.
4. **The full gate.** Run `cargo make test` yourself in this session, in the background (a full run takes longer than
   one foreground command), and wait for it with a Monitor. Log to the scratchpad. It runs every step the loop's changes
   need, ending with the coverage ratchet.

   **Red** → dispatch `story-builder` with the fix-up prompt below, quoting the failing steps and their error lines from
   the log (not the whole log). Check its result as in steps 2 and 3 of "Per story", and look at the use cases it lists
   as in step 1. What it defers goes to Ralph. Then run the gate yourself again: the green gate of a run does not
   replace yours. At most two fix-up runs; still red → skip steps 5 and 6: the stories stay at `built`, nothing is
   published, and the failures with the stories that likely caused them go to the top of Ralph's list.
5. **The books,** once the gate is green. For every story of this loop whose plan is `built`: `T mark <ref> done`, and
   tick its box in `_bmad-output/next-stories.md` (`- [x]`). A design-round item at the top of that file that a story
   settled gets ticked too. A text a story's Notes mark "applied by the story loop after the gate" goes into its epic or
   ticket file now. If `coverage-baseline.txt` changed (the ratchet raises it), stage it too. Commit:
   `chore(tickets): Stories <refs> done`.
6. **Publish the design system** (Ralph, 2026-12-18), only if a commit of this loop changed
   `_bmad-output/implementation-artifacts/design_system/`: parts A and B of the skill `design-artifacts`. A failed check
   or a refused publish goes into the report and stops nothing.
7. **The final report** (below).

## Prompts

Never put a plan's path into a closing-run prompt: build-auto would treat it as the plan to resume and start a follow-up
review of the finished story instead. Quote the items in full, and rewrite self-references ("this plan", "this story")
and plan paths as "Story <ref>'s plan" / "Story <ref>". Only the follow-up prompt and the resume prompt begin with a
plan's path.

Every prompt names `run-rules.md`. Only then does a run list the file in its plan's `context:`, where its subagents find
it.

**Story run:**

```text
ticket <ref>

Story <ref> — <title>. Read `.claude/skills/story-loop/run-rules.md` first and follow it.
```

**Closing run:**

```text
Closing run of the story loop <refs>: work off exactly these items, nothing else. Each comes from the run of the
story it names, or from a check at the loop's end. This is not a ticket from the tree: it is new work with its own
plan; no story's finished plan is to be resumed or reviewed. Read `.claude/skills/story-loop/run-rules.md` first
and follow it.
Review selection: <quick or thorough>.

1. <summary>
   From: <Story <ref>, the visual check, or the proof check of Story <ref>>
   Location: <location, all of them>
   Severity: <severity>
   Evidence: <evidence, in full; for a place of the visual check the use case, what the picture shows, and the
   card or rule it breaks; for the proof check the criterion in its own words, and what is missing or different>
2. …

For each item: verify it against the current code first. Fix it if it is real; reject it with the reason if it
is false or not worth the added complexity. Defer it only when the fix needs a product decision from Ralph.
Change code only as far as an item needs. Under `## Auto Run Result`, list every item by its number with its
outcome: fixed, rejected (reason) or deferred (what Ralph must decide).
```

The review selection is `quick` when every item is `low`, else `thorough` (Ralph, 2026-12-19). `quick` is BMad's one
reviewer. Only this prompt and the resume prompt of such a run name a selection. All other runs, follow-up reviews too,
use our setting, `thorough`.

**Follow-up review:**

```text
<the plan's absolute path>

Follow-up review pass of the finished plan of <which run>. Read `.claude/skills/story-loop/run-rules.md` first
and follow it.

Before you commit, read the plan's "Witnesses" entries against the tests they name. Repair a test that cannot
fail on the change it is listed for, and give a change of behaviour without an entry its test and its entry.
```

`<which run>` here and in the next prompt is one of these: "Story <ref>", "the closing run of the story loop <refs>",
"the fix-up run after the story loop <refs>". For a closing run that ran early, add "before Story <ref>".

**Resume** (after a run that was cut off):

```text
<the plan's absolute path>

The run of this plan was cut off: <which run>. Resume it. Read `.claude/skills/story-loop/run-rules.md` first and
follow it.
```

For a closing run add the line `Review selection: …` of its first prompt. For a fix-up run add: "Its section "Checks
instead of the full gate" does not apply: this run runs the full gate."

**Proof** (for a `general-purpose` agent, not `story-builder`):

```text
Check whether Story <ref> of Zanshin was built as asked. Read only: change no file, run no test, start no
program, dispatch no agent. Your working folder is the repository.

The story: <`story_file` of T find; without one, the story's entry in `epic_file`>
Its plan: <the plan's path>

Take each thing the story asks for: every acceptance criterion by its ID, or in a story without criteria every
requirement of its text, numbered by you. Do not take the list from the plan. For each, find the code that does
it and what proves it: a test that fails when the code no longer does what was asked. Open that test and read
it. The plan and its "Witnesses" tell you where to look; their word is no proof. Where the story itself asks for
another check than a test, such as a search, do that check: its result is the proof. For a test that had to fail
before the change, its entry under "Witnesses" is enough.

Return one Markdown table, in German, for a reader who does not read the code:

| Nr. | Verlangt | Beleg | Stand |

- Verlangt: one plain sentence, what happens for the user or what the code now guarantees. No class names.
- Beleg: what the test does and checks, in half a sentence, then its file and name.
- Stand, one of these:
  - `anders gebaut`: the code does something else than the story asks. Say what, and who decided it, if a plan or
    the story's Notes say so.
  - `kein Beleg`: the code does it, no test would notice if it stopped.
  - `teilweise`: the test proves less than the story asks. Say what is missing.
  - `nur mit dem Auge`: only a look at the app can tell. Say where to look.
  - `belegt`.

Sort the rows by Stand, in the order above. When the story leaves two readings open, say under the table which
one was built. Add nothing else: no praise, no other findings, no advice.
```

**Fix-up run** (after a red final gate; this run DOES run the full gate):

```text
Fix-up run after the story loop <refs>: make `cargo make test` green, nothing else. This is not a ticket
from the tree: it is new work with its own plan; no story's finished plan is to be resumed or reviewed. Read
`.claude/skills/story-loop/run-rules.md` first and follow it, except its section "Checks instead of the full
gate": this run does run the full gate.

Failing gate steps (from the loop's final `cargo make test`):
1. <step name>: <the error lines, in full>
   Likely from: Story <ref> (<why>)
2. …

Fix each failure at its cause. A coverage regression is fixed by adding tests, never by lowering
coverage-baseline.txt or adding an exclude_prefix. Change only what a failure needs. Finish with a green
`cargo make test` (commit a raised coverage-baseline.txt with the fix). If you cannot fix one of the failures,
keep the fixes of the others, put it into `deferred:` and finish as `built`: the loop runs the gate again. Under
`## Auto Run Result`, list every failure by its number with what fixed it, or why it is still red.
```

## Final report

One block per story:

- final status (`done`, `built`, `blocked`, or not started and why) and commits;
- its size, the changed lines without generated files and without the test folders, from the plan's `baseline_revision`
  to the last commit of its story run and the follow-up passes of that run:

  ```bash
  git diff --shortstat <baseline>..<last commit> -- app packages crates schemas ':!*/test/*' ':!*/tests/*' ':!*generated*' ':!*_localizations*' ':!*.g.dart' ':!*.inject.dart' ':!*/bindings.dart' ':!*/zanshin_ffi.h'
  ```
- what it asked for and what proves it: the table of "Asked and proven", brought up to date after the closing run, the
  rows that are not `belegt` first. A story that is blocked gets no table;
- the pictures of its use cases from the visual check (send the files), or why there are none;
- deferred items counted as fixed / rejected / record / covered, design system code and handed on (each with the
  ticket) / for Ralph;
- follow-up review passes run (per plan) and their patched counts; a `followup_review_recommended: true` still set after
  the second pass, with its named risk;
- changes of behaviour without a witness entry, a plan without `run-rules.md` in its `context:`, and the plan's
  `warnings:` except the two that step 2 of "Per story" calls no fault.

Then, for the whole loop:

- the closing run, and one that ran early: status, commits, size (the command above), review selection, and for which
  later story it could not wait;
- the final gate: green or red, its duration, the fix-up runs it needed and their commits, a raised coverage baseline;
- the design system: published (version), not changed, or why the publish failed;
- per reviewer, how many findings were kept and how many rejected, over all plans of the loop:

  ```bash
  rg -IN '^\s*- `\[' <plans> | rg -v '— `?carried' | rg -o '`\[(?P<outcome>patch|defer|bad_plan|intent_gap|reject)\]` \((?P<reviewer>[a-z-]+)\)' -r '$reviewer $outcome' | sort | uniq -c
  ```
- an epic whose last open ticket is done now: propose BMad's retrospective (`bmad-method:bmad-retrospective`).

Then one list of everything waiting for Ralph across all stories — the for-Ralph items with their reasons and the plan
they sit in, notes `T note` refused, closing-run deferrals, `hitl` items a story deferred, blocked conditions, places
the visual check left open, and processes a run left behind — merging items that ask Ralph for the same action. For
each for-Ralph item, say whether it could become a ticket; Ralph decides which do.

## App check

Ralph often asks, after the report, for a check of the stories in the running app. Many of its cases are rare in daily
use: nobody would notice if one broke later. So each case must stay checked after that day (Ralph, 2026-12-19). The loop
is over now, so you write the missing tests yourself.

A case that failed is a finding for Ralph, and its fix brings its test. For each case that passed:

1. **Find its tests:** for every statement of the case, the test that fails when the app stops doing this. Open it and
   read what it does and expects; a fitting name proves nothing. Where a case combines two things (two remotes, and the
   first one refuses), a test for each alone does not hold it. If you are still not sure, break the code, run the test,
   and put the code back.
2. **No test fails for a statement?** Write one now, or extend one, as "What a test must prove" in
   `_bmad-output/project-context.md` says: at the level of the defect, and seen failing while the code is broken. A
   native part gets its test in `app/macos/RunnerTests/`.
3. **What no test can show goes into `docs/app-check.md`:** where the case depends on something that macOS does of its
   own, such as making ⌃↩ the context-menu key, ordering the windows after Mission Control, or speaking with VoiceOver.
   A test only hands our code the event that macOS would send. Add an entry in the form of the others, or extend the one
   that covers a part of the case. Steps 1 and 2 still apply to our own part.

Report one table in German with three columns: the case, its result, and the tests that hold it (file and name), plus the
number of its entry in `docs/app-check.md` if it has one. Say which tests and entries are new. After new tests run
`cargo make test`, then ask Ralph whether to commit them.
