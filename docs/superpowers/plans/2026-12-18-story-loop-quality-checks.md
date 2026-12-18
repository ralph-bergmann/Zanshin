# Quality Checks in the Story Loop Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every ticket and every change in the story loop is checked against Zanshin's written rules for architecture,
design and terms, and the loop notices by itself when a BMad update needs work from us.

**Architecture:** First the documents that hold the rules become correct and short. Then three BMad settings files bring
them into Sofia's ticket check and into the review, and the loop's own files move onto BMad's contract for unattended
runs. Last, the new reviewers are tried on old changes and the whole loop on three stories.

**Tech Stack:** BMad 7.2.1 settings (TOML), Markdown skills, one Python script with the standard library only, the
artifacts tools for publishing. No product code, except in the trial loop.

**Spec:** `docs/superpowers/specs/2026-12-18-story-loop-quality-checks-design.md`. "Part n" below means a part of its
Design section.

## Global Constraints

- BMad's skills stay unchanged. Nothing is installed.
- No renaming in existing code. The file layout of `design_system/` stays.
- `AD-n`, the pattern numbers and the ADR numbers keep their meaning. Code cites the patterns as `AR-P-n`.
- `project-context.md` stays under 50,000 bytes. Sections that other files cite keep their names: "Property of every
  test suite", "Testing Rules", "Performance assertions", "Code Quality & Style Rules", "Critical Don't-Miss Rules",
  "Dart", "zanshin-jj", "Documentation".
- A fresh subagent checks every statement a standing document makes about the code against the file it describes.
- English, Plain Language, `must` for requirements, lines up to 120 characters. Run the `humanizer` skill on each
  document before its last step.
- Work on `main`. Ralph's approval of this plan covers the commits it names. Nothing is pushed. Every commit ends with
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- `.claude/settings.json` carries a change that is not part of this work. Never stage it.

Short names below: `DS` = `_bmad-output/implementation-artifacts/design_system`, `INIT` =
`_bmad-output/initiative-zanshin`, `SKILLS` = `~/.claude/plugins/cache/bmad/bmad-method/7.2.1/skills`, `T` =
`uv run _bmad/method/scripts/tickets.py --project-root "$PWD"`.

## Review Focus

1. Ralph uses Zanshin or the catalogue while a loop runs. A run must not start the app itself, and neither a run nor the
   loop may stop a process Ralph started. → Task 6, scenarios 5 and 7
2. The screen is locked or the windows are covered during a visual check, so the pictures are old. The check must count
   as not done, never as passed. → Task 6, scenario 6
3. A BMad update drops or renames a field our settings use. The loop must stop before the first story. → Task 5, step 5
4. A loop changes nothing visible and nothing in the design system. It must not open the catalogue or publish, and the
   report must say so. → Task 6, scenario 9; Task 7, step 4
5. Another session has published the design system in the meantime. Its state must not be overwritten unread.
   → Task 7, step 2

## Files

| File | Task | Purpose |
|---|---|---|
| `INIT/glossary.md` (new) | 1 | Terms |
| `_bmad-output/project-context.md` | 2 | How to write, test and commit code; list of the standing documents |
| `INIT/architecture-zanshin/architecture-zanshin.md` | 3 | Parts, layers, decisions `AD-n` |
| `DS/readme.md`, `DS/components/push/PushDialog.prompt.md`, `DS/components/settings/ImmutablePage.prompt.md` | 4 | Design rules |
| `CLAUDE.md` | 4, 6 | Two corrections; pointer to the gate rule |
| `.claude/skills/story-loop/check_settings.py` (new) | 5 | Tests our BMad settings |
| `_bmad/custom/rules.toml`, `_bmad/custom/bmad-agent-po.toml` (new), `_bmad/custom/bmad-build-auto.toml` | 5 | Settings |
| `.claude/skills/story-loop/run-rules.md` (new) | 6 | The rules for one run |
| `.claude/skills/story-loop/SKILL.md`, `.claude/agents/story-builder.md` | 6, 7 | The loop |
| `.claude/skills/design-artifacts/SKILL.md` | 7 | Automatic publishing |

---

### Task 1: Glossary

**Files:** Create `INIT/glossary.md`

**Interfaces:** Produces the table `| Term | Meaning | In the code | Not |`. Tasks 2, 3, 5, 8 and 9 read it.

- [x] **Step 1: Commit the design and this plan** — `docs(plan): quality checks in the story loop, design and plan`

- [x] **Step 2: Collect the names in use** with three read-only subagents. Each returns `thing — every name used for it,
  with count and one place each`.
  - App texts: `app/lib/l10n/app_en.arb`, `packages/zanshin_ui/lib/l10n/zs_en.arb`
  - Design: `DS/readme.md` from "Content fundamentals" to "Workspaces", and all `*.prompt.md` cards
  - Code and tickets: public types in `app/lib/src/features/`, `packages/zanshin_ui/lib/src/` and `crates/*/src`, and
    the ticket titles of Epics 10 to 15

- [x] **Step 3: Draft the glossary.** A term gets a row only when it has two names in use, when Zanshin made it up
  (island, rail, peek, card, stack …), or when a Git user expects another word. jj's own terms otherwise stay in jj's
  glossary: `git -C ../jj show v0.48.0:docs/glossary.md`. The file starts with the three rules of part 1 (jj's word
  wins, one name per part of the UI, jj's text is shown as jj wrote it). `rg -w` must find every name in the column "In
  the code".

- [x] **Step 4: Ask Ralph once.** One table with every term that has more than one name: the names with their counts,
  the proposal, the reason. He may accept all proposals with one answer. Write his decisions into the glossary.

- [x] **Step 5: List what still differs.** For each word in the column "Not", run
  `rg -n -w "<word>" app/lib/l10n/app_en.arb packages/zanshin_ui/lib/l10n/zs_en.arb`. Keep the hits for Task 9: Ralph
  decides there whether the wording story corrects them.

- [x] **Step 6: Commit** — `docs(glossary): one name for each thing in Zanshin`

### Task 2: `project-context.md`

**Files:** Modify `_bmad-output/project-context.md`

**Interfaces:**
- Consumes: the glossary.
- Produces: a list of the standing documents at the top; the patterns as `AR-P-1` to `AR-P-9`; the list of changes
  `<scratchpad>/rule-changes.md` with one line per old rule: kept, moved to, changed or removed, with the reason.
  Tasks 3 and 4 add to that list.

- [x] **Step 1: List the rules of today.** A subagent writes `<scratchpad>/rules-before.md`: every rule of the file, one
  line each, with its line number.

- [x] **Step 2: Rewrite the file** as part 1 says. The corrections stand in Story 14.16 (`T find 14.16`): items 1, 2 and
  4, from item 6 the statement about what the oracle reads, and the note from Story 14.7. Leave the `Isolate.run` rule
  as it is. Take over the patterns `P-1` to `P-9` from the architecture document as `AR-P-1` to `AR-P-9`, the names the
  code cites.

- [x] **Step 3: Check the facts.** A fresh subagent gets the new file and no explanation. For every statement about the
  code it returns `true`, `false` or `not found`, with file and line. Correct the file until every answer is `true`.

- [x] **Step 4: Check that no rule got lost.** Write `rule-changes.md`. Another fresh subagent compares
  `rules-before.md`, the new file and the list. Expected: every old rule is in the new file or in the list.

- [x] **Step 5: Check size and names.** `wc -c _bmad-output/project-context.md` prints less than 50000.
  `rg -o "AR-P-[1-9]" _bmad-output/project-context.md | sort -u` prints nine names. Every section that
  `rg -n "project-context" app packages crates docs CLAUDE.md README.md .claude` shows as cited is still there under
  that name.

No commit yet. Task 4 asks Ralph once for Tasks 2 to 4.

### Task 3: Architecture document

**Files:** Modify `INIT/architecture-zanshin/architecture-zanshin.md`

**Interfaces:** Produces the decisions `AD-1` to `AD-8` and the app's decisions from `AD-9` on. Task 5 names the file in
its questions and reviewers.

- [x] **Step 1: Write it with Winston.** Invoke `bmad-method:bmad-agent-architect` to update this document as an
  architecture spine, from the code as it is. The path stays; no second file. Answer Winston's questions from part 1 of
  the spec, the ADRs and the code. A question only Ralph can answer goes into the round of Task 4.
  - `AD-1` to `AD-7` as ADR-0001 and ADR-0002 have changed them, `AD-8` from ADR-0003, then layers, controllers, windows
    and strings of the app.
  - Each decision has the fields of BMad's template (`Binds`, `Prevents`, `Rule`, `Why`) and links its ADR, if any.

- [x] **Step 2: Check the facts** as in Task 2, step 3.

- [x] **Step 3: Check the citations.** A fresh subagent takes every place that
  `rg -n -o "AD-[0-9]+" app packages crates schemas docs` finds and compares it with the new text. Expected: each place
  means the decision the document gives under that number.

- [x] **Step 4: Add every removed or changed rule** to `rule-changes.md`.

### Task 4: Design rules, `CLAUDE.md`, Ralph's approval

**Files:** Modify `DS/readme.md`, `DS/components/push/PushDialog.prompt.md:1`,
`DS/components/settings/ImmutablePage.prompt.md:13`, `CLAUDE.md`. After Ralph's answer on the MCP server also
`README.md` and `INIT/initiative-zanshin.md`.

**Interfaces:** Produces the approved standing documents. Task 7 publishes the changed design system.

- [x] **Step 1: Correct the jj version** in `DS/readme.md` (lines 198, 367, 404) and the two cards: 0.46 becomes 0.48.
  Before that, check each command and option these places name with `jj <command> --help` of jj 0.48.0, and correct
  what 0.48 no longer has. The entries in the Sync section stay as they are.

- [x] **Step 2: Add Ralph's two decisions** with name and date, in the words of part 1: the Mac rule (2026-12-10) under
  "Windows", the rule about texts (2026-12-17) under "Content fundamentals".

- [x] **Step 3: Correct `CLAUDE.md`** in the two places of Story 14.16 (items 2 and 4). Write the proposal for the rules
  it repeats as a list: rule, the place in `project-context.md`, keep or drop.

- [x] **Step 4: Ask Ralph once.** Show `rule-changes.md`, then these questions, each with a proposal: Is the MCP server
  off or still planned? Does `CLAUDE.md` drop the repeated rules? Are the app's architecture decisions right? Add what
  is open from Task 3. Work his answers in.

- [x] **Step 5: Note it on Story 14.16:** `T note 14.16 "Done ahead of this story on <date>: …"`, naming the items of
  Task 2, step 2, and what is left.

- [x] **Step 6: Run the gate:** `cargo make test`, in the background. Expected: green. `gate-plan` picks the UI and app
  steps because `design_system/` changed.

- [x] **Step 7: Commit** twice: `docs: the standing documents say what the code does` and
  `docs(design-system): jj 0.48, and two of Ralph's decisions`.

### Task 5: BMad settings and their test

**Files:** Create `.claude/skills/story-loop/check_settings.py`, `_bmad/custom/rules.toml`,
`_bmad/custom/bmad-agent-po.toml`. Modify `_bmad/custom/bmad-build-auto.toml`.

**Interfaces:**
- Consumes: the paths of the standing documents.
- Produces: `python3 -I .claude/skills/story-loop/check_settings.py <project root> <folder of the bmad-method skills>`.
  It prints `bmad-method <version>`, then `All settings reach the runs.` (exit 0) or one line per problem (exit 1).
  Task 6 calls it in the preflight. The reviewers are called `project-rules` and `design-and-wording`.

- [x] **Step 1: Write the script.** For `bmad-agent-po` (settings: its own file and `rules.toml`) and `bmad-build-auto`:
  1. Run `_bmad/scripts/resolve_customization.py --check`. Each error and each warning is a problem.
  2. Run `_bmad/scripts/render_skill.py --require-version 2`. The printed page names the folder of the rendered files.
  3. Every string in our TOML files, except the values of `id`, `match` and `review`, must stand in one of the folder's
     `*.md` files, compared with white space folded. Never read `manifest.json`: it also keeps fields BMad dropped.
  4. A missing settings file is a problem.

- [x] **Step 2: Run it.** Expected: exit 1, the two missing files are named.

- [x] **Step 3: Write the settings.** The wording comes from part 2 (questions 1 to 7) and part 3 (reviewers).

```toml
# rules.toml. "bmad-*" would also match bmad-build-auto, which has no [agent] table, and give a warning.
[[rules]]
id = "zanshin-documents"
match = "bmad-agent-*"
[rules.agent]
persistent_facts = ["""<the list at the top of project-context.md names the standing documents; the design rules take \
the place of DESIGN.md and EXPERIENCE.md; a decision that changes a document is written there, never only in a \
ticket>"""]

# bmad-agent-po.toml
[workflow]
refine_before = """<run the Ticket check of `references/validate.md` on the draft before the user sees it, show the \
ticket with what the check changed, ask each open question and a proposed split with your pick; after the approval \
check again only if the ticket changed; a missing decision means: not refined yet, and who settles it>"""
checks.set = ["""<the design rules take the place of DESIGN.md and EXPERIENCE.md>"""]
checks.ticket = ["<that same sentence>", "**Architecture.** …", "**Reuse.** …", "**Same rule elsewhere.** …",
  "**Design.** …", "**Terms.** …", "**Broken rule.** …", "**Size.** …"]

# bmad-build-auto.toml
[workflow]
review = "thorough"
persistent_facts = [
  """<if the invocation names `.claude/skills/story-loop/run-rules.md`: read it first, follow it, list it in the \
plan's `context:`, also on resume>""",
  """<every plan lists in `context:`: project-context.md, the architecture document, the glossary and, for a visible \
change, the cards of the touched components>""",
]
[[workflow.thorough_lenses]]
id = "project-rules"
name = "Project Rules Reviewer"
instruction = """Launch a context-free subagent with this prompt: …"""
[[workflow.thorough_lenses]]
id = "design-and-wording"
name = "Design and Wording Reviewer"
when = "The diff touches `app/lib/`, `app/widgetbook/`, `packages/zanshin_ui/`, an `.arb` file or the design system."
instruction = """Launch a context-free subagent with this prompt: …"""
```

  Each question and each reviewer names its documents by full path from the repository root, because the subagents see
  nothing else. A reviewer's prompt gets the diff as `{diff_file}`, says what to read, what to look for, that a finding
  needs rule, place and consequence, and "Review by inspection only."

- [x] **Step 4: Run the script.** Expected: exit 0, `All settings reach the runs.`

- [x] **Step 5: Try two mistakes,** one at a time, and take each back: `when` → `whenn` in `bmad-build-auto.toml`, and
  `refine_before` → `refine_befor` in `bmad-agent-po.toml`. Expected each time: exit 1 and the name of the wrong field.

- [x] **Step 6: Commit** — `feat(loop): Sofia and the review check against Zanshin's rules`. `.gitignore` excludes
  `_bmad/`, and `git status` does not show the two new files. Add them with `git add -f`. Expected:
  `git ls-files _bmad/custom` lists all three settings files.

### Task 6: The loop and the rules for a run

**Files:** Create `.claude/skills/story-loop/run-rules.md`. Modify `.claude/skills/story-loop/SKILL.md`,
`.claude/agents/story-builder.md`, `CLAUDE.md` (the sentence on the gate rule).

**Interfaces:** Consumes `check_settings.py` and the reviewers' names from Task 5. Produces `run-rules.md`, which every
prompt except the fix-up prompt names.

- [x] **Step 1: Write `run-rules.md`** with these sections:
  - *Checks instead of the full gate:* today's gate rule, word for word.
  - *Witnesses:* what to write down under "Witnesses". The rule itself stays in the Testing Rules.
  - *Standing decisions:* no ledger; matching the jj CLI is decided; design-system changes go to the files in the
    repository.
  - *Documents:* a run may change the design rules and cards of the components it changes, and any document its ticket
    names. It defers every other correction, with the exact text.
  - *Background work* and *Visual check:* the bullets of part 4 that concern a run. A run that cannot stop something it
    started names the process id in its report. For an old picture: `hot_reload`, then a new one; if it is still old,
    write "visual check not done" and why.
  - *Findings of our two reviewers*, in exactly these words:

```text
This replaces the routing in step 4 of bmad-build-auto for entries that only `project-rules` or
`design-and-wording` reported, in a story run and its follow-up passes. Verdicts and the log stay as BMad says.
- Real, and the fix is trivial: `patch`.
- Real, and the fix needs more: `defer`, never `bad_plan` or `intent_gap`. The item names the rule with its document and
  section, the place, and what the fix must do. The closing run fixes it.
- Two written rules contradict each other: `defer`, name both places and write "for Ralph".
In a closing run and its follow-up passes, BMad's routing applies unchanged.
```

- [x] **Step 2: Change `SKILL.md`:**

| Place today | Change |
|---|---|
| "Plans" (lines 31–37) | Keep where the plans of closing and fix-up runs are, and `warnings:`. The rest is in the contract. |
| Preflight 1 | Read `bmad-agent-dev/references/unattended.md`. How a run behaves stands there, how Zanshin works stands here. |
| Preflight 2 | `check_settings.py` takes the place of the render command. "Last compared with BMad 7.2.1": with a newer version, compare the files the loop builds on as part 6 says. |
| Preflight 3 | Note which catalogue processes run already: `pgrep -fl widgetbook/main.dart`. |
| Preflight 5 | Clear a block as the contract says, but never with `ready-for-dev`. Add `plan_checkpoint` and `done_checkpoint` (part 4). |
| Preflight 6 | A story not refined here gets the same Ticket check. A split adds the new ticket to `next-stories.md` and to the loop, with its `after`. |
| Per story 1 | A notice that a run waits for its own background work is not its end. |
| Per story 2 | `context:` names `run-rules.md` (instead of the check for copied rules). Leave out `oversized`. A catalogue process that was not there at the preflight: stop it only if a run's report names it as its own; otherwise leave it and report it. |
| Per story 5 | Findings of our two reviewers go to the closing run. A contradiction between rules goes to Ralph. A look in the catalogue does not keep an item out of the closing run; the whole app does. |
| Loop end | New order: visual check with at most one repair run (part 4, "Visual check, twice", items 2 to 4), gate, books, publishing (Task 7), report. |
| Gate rule, Witness rule | Gone; they stand in `run-rules.md`. The introduction and Per story 2 point there. |
| Prompts | Story, closing and follow-up prompt, and a new resume prompt, say: "Read `.claude/skills/story-loop/run-rules.md` first and follow it." They lose every sentence that stands in that file. The fix-up prompt stays as it is. |
| Final report | Add the size of each story, the pictures, the result of publishing, findings kept and rejected per reviewer, and BMad's retrospective when an epic is finished. Publishing is no longer on Ralph's list. |

  Size of a story: added and removed lines between its `baseline_revision` and its last commit, without tests, generated
  files and planning files.

- [x] **Step 3: Change `story-builder.md`:** final states `built` and `blocked`; the gate sentence names `run-rules.md`;
  the ban on background work (line 19) becomes a pointer to "Background work" in that file. Change the pointer in
  `CLAUDE.md` too.

- [x] **Step 4: Check that each rule stands once.** `rg -l "do NOT run the full quality gate" .claude _bmad CLAUDE.md`
  prints only `run-rules.md`. `rg -c "run-rules.md" .claude/skills/story-loop/SKILL.md` prints at least 4, one for each
  prompt.

- [x] **Step 5: Ask a fresh subagent.** It reads only `SKILL.md`, `run-rules.md`, `story-builder.md`, the contract and
  BMad's `step-04-review.md`, answers with the sentence it relies on, and lists contradictions between the files.

| # | Question | Expected |
|---|---|---|
| 1 | Story run: `project-rules` finds a second helper; the fix needs a new parameter. | Deferred, no rebuild |
| 2 | The same in a closing run. | BMad's routing |
| 3 | Two of our rules contradict each other. | Deferred, both places named, goes to Ralph |
| 4 | A test takes 12 minutes. | May wait in the background; the report comes when nothing runs any more |
| 5 | A button changed its colours. What does the run start? | The catalogue, never the app itself |
| 6 | The picture shows the old colours after a `hot_reload` too. | "Visual check not done", never passed |
| 7 | After a run, a catalogue process is there that was not there at the preflight. | Stops it only if the run's report names it; otherwise leaves it and reports it |
| 8 | Which rules does a fix-up run get? | Not `run-rules.md`; it runs the full gate |
| 9 | The loop changed only Rust code. | No visual check, nothing published, the report says so |
| 10 | A run was cut off. | Resume prompt, names `run-rules.md` |

  Expected: ten right answers, no contradiction. Correct the text, not the questions.

- [x] **Step 6: Commit** — `feat(loop): runs follow one rules file, and the loop looks at what it built`

### Task 7: Publishing the design system automatically

**Files:** Modify `.claude/skills/design-artifacts/SKILL.md` (description, A, B), `.claude/skills/story-loop/SKILL.md`
(loop end), the memory file `design-system-publish-pending.md`.

**Interfaces:** Consumes the design-system commit of Task 4.

- [x] **Step 1: Say when.** A starts with: after every commit that changes `design_system/`, in a session with Ralph and
  at the end of a loop (Ralph, 2026-12-18). Both artifacts must still be private (`get_artifact` says `read: owner`);
  otherwise ask Ralph.

- [x] **Step 2: Say how,** so that a loop can do it alone. A and B name today's tools: `list_files`, `read_file`,
  `publish_files` (mode `patch`), `copy_file`, `edit_version`. Publish only files whose checksum differs from
  `list_files`, plus the index; `tokens.json` differs by its build date alone. Read the index right before publishing.
  After a refusal, read it again and try once more; a second refusal goes into the report.

- [x] **Step 3: Publish the change of Task 4** by following only the skill's text. Expected: `lastChange` in
  `project/design-system.json` has today's date, all checksums match, and the canvas names the new version.

- [x] **Step 4: Compare again.** Expected: nothing differs, nothing is published.

- [x] **Step 5: Commit** — `feat(design-system): publish after every change`. Then shorten the memory file to the date
  of the last publish and a pointer to the skill.

### Task 8: Try the reviewers on old changes

**Files:** Modify `_bmad/custom/bmad-build-auto.toml` if a reviewer's text must change.

**Interfaces:** Consumes the two reviewers' instructions from Task 5.

| Case | Old change | What a later story repaired; counts as found when a finding names it |
|---|---|---|
| Controls | 14.27, `c2845b4ded13..c9a8325f` | 14.76: other forms with a gold primary still let a focused button take Return |
| Wording | 14.111, `d1cfb121a8d5..7b96f31e` | 14.114: other places show `name@remote` without jj's quotes |
| Duplicate code | 14.35, `a16953a74f60..8a836a2d` | 14.41: the two diff layouts scroll sideways in two ways |
| Windows | 14.77, `7e812be6b698..bfa65231` | 14.86: ⌘` and the Window menu bring another window in front of an open confirmation |
| Keyboard | 14.113, `fd7466055a79..e20d2501` | 14.116: ⌃↩ puts a line break into a single-line field, or opens About |
| No known flaw | 14.119, `091819077484..4a876ad2` | — |
| No known flaw | 14.46, `aca9cf9b576e..539ec5c9` | — |

- [x] **Step 1: Prepare each case.** `git worktree add --detach <scratchpad>/case-<n> <end>`, copy the four standing
  documents of today over the old ones there, and write `git diff <base>..<end>` to `<scratchpad>/case-<n>.diff`.

- [x] **Step 2: Run both reviewers on each case** with their text from the settings. Add: "Do not report that a document
  is wrong." Do not tell them that a flaw is known.

- [x] **Step 3: Judge the findings.** One fresh subagent per case gives each finding a verdict by the section "Classify"
  of BMad's `step-04-review.md`, against the old code. It does not know the known flaw either.

- [x] **Step 4: Count.** Passed: at least 3 of the 5 flaws found, and no more than 60 % of all findings rejected. Not
  passed: change the reviewers' text and repeat steps 2 to 4, at most twice. Still not passed: Ralph decides with the
  numbers.

- [x] **Step 5: Clean up and commit.** `git worktree remove --force` for each case; the copied documents are its only
  changes. Run `check_settings.py` again (exit 0) and commit a changed text as `fix(loop): …`. Tell Ralph the numbers of
  every round.

### Task 9: Three tickets through Sofia's new check

**Files:** The ticket files Sofia writes in Epic 14, `_bmad-output/next-stories.md`

**Interfaces:** Produces three refined stories for Task 10.

- [x] **Step 1: The wording story.** Invoke `bmad-method:bmad-agent-po` to create a story in Epic 14 from part 5. Ralph
  decides: curly apostrophes in all app texts (proposal: yes), and whether the story also corrects the texts found in
  Task 1, step 5.

- [x] **Step 2: Refine 14.130 and 14.131** the same way.

- [x] **Step 3: Check Sofia.** For each ticket: the check ran before Ralph saw the ticket, all seven questions have an
  answer, and open decisions came as questions with a proposal. If one is missing, correct `refine_before` or the
  question, run `check_settings.py`, and refine that ticket again.

- [x] **Step 4: Commit** — `chore(tickets): refine Stories 14.<new>, 14.130 and 14.131`

### Task 10: Trial loop

**Interfaces:** Consumes everything above.

- [x] **Step 1: Ask Ralph about `.claude/settings.json`.** The loop needs a clean tree. Keep his decision in step with
  the sentence in `story-builder.md` that the project settings deny `sed`, `python -c` and `cat >`.

- [ ] **Step 2: Run** `/story-loop 14.<new> 14.130 14.131`.

- [ ] **Step 3: Check the result** against "Trial loop" in the spec:
  - every plan lists `run-rules.md` in `context:`; `lenses_ran` names `project-rules`, and `design-and-wording` where
    the diff has visible parts;
  - the report has a picture of every touched use case in light and dark;
  - the full gate ran once, and again only because of a fix-up run;
  - no run left a process behind: `pgrep -fl widgetbook/main.dart` shows only what Ralph started;
  - the published design system matches the repository.

- [ ] **Step 4: Report the numbers:** minutes and tokens per run (from the notice of each dispatch) and, per reviewer,
  findings kept and rejected. Ralph decides for each reviewer: keep, change or drop.
