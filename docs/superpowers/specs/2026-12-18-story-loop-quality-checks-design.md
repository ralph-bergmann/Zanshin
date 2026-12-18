# Quality checks in the story loop — design

Approved by Ralph on 2026-12-18 (console session), with two changes of his that are worked in below: runs may work in
the background, and the design system is published automatically. A fresh reader had checked the draft against the
repository and BMad 7.2.1. After the approval Ralph asked whether large stories can be split. The answer is question 7
in part 2; it waits for his yes.

## Intent

Agents build Zanshin. Its code and its UI must have the same high quality from story to story: one architecture, one
vocabulary, one set of controls, nothing that feels like slop. Ralph asked for checks of design, architecture and
domain language around Sofia. He also wants to spend less time on updating the loop when BMad changes.

Words used here:

- **Loop:** our skill `/story-loop` (`.claude/skills/story-loop/SKILL.md`).
- **Run:** one unattended pass of `bmad-build-auto`, started by the loop.
- **Reviewer:** one of the subagents that read a run's diff. BMad calls it a lens.
- **Standing documents:** the four documents that hold the project's rules (Design, part 1).
- **Contract:** BMad's description of unattended runs, `bmad-agent-dev/references/unattended.md` in the BMad plugin.

## What is wrong today

1. **The review does not know our rules.** BMad's thorough review has four reviewers. They get the diff and, depending
   on the reviewer, the task or the run's claims. None gets our rules. The only reviewer that reads rule files belongs
   to the `quick` set, and 113 of the 116 plans in Epic 14 used `thorough`.
2. **Runs rarely see the design and never the architecture.** 104 of the 116 plans name files of the app or of
   `zanshin_ui`. 39 list a design card in `context:`. None lists the design rules or the architecture document.
3. **Later stories repair what got through.** Sorted by title: the default button (14.27, 14.76, 14.85), ids (14.53,
   14.119), names (14.114, 14.117), jj's words in messages (14.50, 14.51, 14.64, 14.130), wording around Push (14.123,
   14.124, 14.128), diff scrolling built twice (14.38 to 14.44).
4. **The documents cannot be checked against yet.**
   - `project-context.md` (80 KB) contradicts itself in places, keeps its own amendment history and describes things
     that do not exist. Story 14.16 lists them.
   - The architecture document is from 2026-05-15. It names jj-lib 0.41.0 and calls the Flutter UI out of scope.
   - The design rules (`design_system/readme.md`, 221 KB) are about 60 % history. They and two cards still name jj
     0.46; we build against 0.48.
   - There is no glossary. The same window is called Push window, Push sheet and Push dialog.
   - The MCP server is "declined" in the initiative file, "planned" in Story 14.16 and "experimental" in `README.md`.
5. **The visual check is often skipped.** `project-context.md` demands it for every UI change. `story-builder.md`
   forbids background processes, so 14 plans left the check to Ralph. Other runs started the catalogue all the same.
6. **Rules are copied.** The gate rule and the witness rule stand in nearly every plan, because the implementing
   subagent reads only the plan and the files in its `context:`. They take about 650 of the 1,600 tokens that BMad
   allows a plan. 97 of 113 plans are longer and carry the warning `oversized`, which the loop then reports. No plan in
   Epic 14 has carried any other warning.
7. **Nobody checks the size of a story.** `oversized` measures the text of the plan, not the story: 30 of the 47 stories
   with fewer than 150 changed lines carry it too. The size matters, though. How often a later review pass still found
   errors of medium or high severity, by changed lines without tests and generated files:

   | Changed lines | Stories | A later pass still found such errors |
   |---|---|---|
   | under 150 | 47 | 1 (2 %) |
   | 150 to 499 | 35 | 8 (23 %) |
   | 500 and more | 33 | 21 (64 %) |

   This shows a connection, not that splitting cures it. Per changed line, large stories do not have more errors. By
   their titles, about half of the 33 large stories hold two or more outcomes.

## Goals

1. Every ticket is checked for architecture, design, terms and size before Ralph approves it.
2. Every change is reviewed against the written rules, and every visible change is looked at before the loop ends.
3. Every rule stands in one place, is current, and is short enough for a reviewer to read in full.
4. A BMad update needs little work from us, and the loop notices by itself when it needs some.

## Non-goals

- No agent with memory, no new agent, nothing to install.
- No switch to `bmad-loop` now.
- No renaming in existing code. A name that differs from the glossary changes when a story touches it.
- No unattended check in the whole app. It needs Ralph's permission for computer use and stays with a session he
  attends.
- No new check for code that Claude changes directly in a session with Ralph. Such a change does not pass through
  `bmad-build-auto`, so its reviewers do not see it.
- The order of stories, the closing runs and the one full gate at the loop's end stay as they are.

## Anti-goals

- More conversations per story for Ralph, unless a decision is missing.
- Reviewers that report taste.
- The same rule in two files.
- A loop that stops because two of our rules contradict each other.

## Constraints

- BMad's skills stay unchanged. Everything goes through `_bmad/custom/`, our loop files and the standing documents.
- Ralph's decisions stand: one full gate at the loop's end (2026-10-20), matching the jj CLI is decided (2026-10-23),
  no ledger and no new ticket without his word (2026-12-01). Two older rules end with his decisions of 2026-12-18: the
  ban on background processes in runs, and "publishing the design system is Ralph's" (2026-12-02).
- The numbers of patterns and decisions keep their meaning. Code and docs outside planning cite the patterns
  (`AR-P-n`) 126 times, `AD-n` 63 times and the ADRs 238 times.
- Sections of `project-context.md` that other files cite by name keep that name. "Property of every test suite" alone
  is cited 35 times.
- The file layout of `design_system/` stays, because tests, `xtask` and the published artifact use it.

## Approaches

### How the checks get into the loop

- **A: Sally and Winston talk through every story.** Thorough, but two more conversations per story for Ralph.
- **B: Checks through BMad's own settings, documents corrected first.** Ralph chose this one. It costs longer runs and,
  at first, false alarms.
- **C: Our own agent with memory.** It needs BMad's toolsmith and is made for work with one person. Its memory can
  drift, and BMad does not document it for unattended runs.

BMad's order for a new epic stays as it is: UX and architecture are settled before the epic is cut into stories. A
single story needs Sally or Winston only when it needs a decision that no standing document holds.

### What the loop stands on

Ralph asked whether `bmad-loop` is the better base, because the BMad people keep it current.

- **`bmad-loop`** is a separate Python program that starts Claude sessions in tmux. It keeps its state on disk, waits
  out usage limits, builds in parallel worktrees and can let another model review. It does not fit yet:
  - Its mode for our ticket tree is marked experimental and is in no release. The last release, 0.13.2, is from
    2026-10-10. The mode was tested with a 6.13 pre-release of BMad; we use 7.2.1.
  - It does not find skills in the Claude plugin cache, where our BMad lives. We would install BMad a second time and
    keep both current.
  - It starts Claude with all permission prompts off, unless we write our own profile.
  - It keeps a ledger and verifies per story. It has no closing run and no gate at the end. That contradicts Ralph's
    decisions above.
  - Three open issues would hit us: [a usage limit counts as a finished
    session](https://github.com/bmad-code-org/bmad-loop/issues/1109), [a ticket with high risk can end without a
    review](https://github.com/bmad-code-org/bmad-loop/issues/1106), and [one unrefined ticket pauses the whole
    run](https://github.com/bmad-code-org/bmad-loop/issues/1096).
  - It would save little upkeep. Of 30 commits to our two loop files since 2026-10-17, three were caused by a BMad
    update and at most two more in part. The others hold our own rules, which we would maintain there too.
- **Amelia's unattended mode** is part of the BMad we have installed. It builds the ready tickets in tree order and
  reports. It does not know Ralph's order, sorts no findings, and has no closing run and no final gate. Our additions
  would be longer than the original.
- **`/story-loop` on top of BMad's contract** is Claude's recommendation. The contract is the text behind Amelia's mode.
  The loop reads it at every start and keeps only what is Zanshin's own, so what BMad changes about its runs reaches us
  without an edit.

`bmad-loop` deserves another look when its ticket mode is released and no longer experimental, when it finds plugin
skills, and when the three issues are solved. Everything in this design except the loop's own files works there too.

## Design

```text
Preflight, with Ralph   Sofia refines a ticket; it is checked BEFORE Ralph approves it      new
Each story              run; it looks at its own visible changes in the catalogue           new
                        BMad's four reviewers + project rules + design and wording          new
                        follow-up review and closing run as today
Loop end                last look at everything touched, at most one repair run             new
                        full gate, books
                        publish the design system if it changed                             new
                        report with pictures
```

### 1. Standing documents

| Document | Holds | Work |
|---|---|---|
| `_bmad-output/project-context.md` | How to write, test and commit code here. Opens with a list of the standing documents and what each holds. | Rewrite |
| `_bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md` | The parts of Zanshin, who may call whom, the decisions `AD-n`. | Rewrite |
| `_bmad-output/implementation-artifacts/design_system/readme.md` and the `*.prompt.md` cards | What the user sees: design rules, wording rules, windows, components. | Correct |
| `_bmad-output/initiative-zanshin/glossary.md` | Terms. | Create |

**For all four:**

- Each rule stands once, as it holds today, in the document this table gives it. A later change replaces the text; git
  keeps the history. A name and date after a rule (`Ralph, 2026-10-23`) may stay, because it shows that the point is
  decided.
- Every statement about the code must be checked against the file it describes, by a fresh subagent.
- Ralph gets a list of every rule that goes or changes, with the reason, and approves it.
- A run may change the design rules and cards of the components it changes, as today, and any document its approved
  ticket names. Every other correction goes to Ralph with its exact text. After his yes it gets its own commit.

**`project-context.md`:** items 1, 2 and 4 of Story 14.16, the note on it from Story 14.7, and from item 6 the statement
about what the oracle reads. The `Isolate.run` rule waits for the benchmark of 14.14. The file must stay under 50 KB, so
one read returns it whole. The rest of 14.16 stays there: the comments in the code, `docs/graph-layout.md` and
`docs/ffi-abi.md`. The ticket says which parts are done, as it already does for item 7.

**Architecture document:** written with Winston in BMad's form of an architecture spine, from the code as it is. It
covers the Rust workspace, the FFI, the worker isolate, the packages and the Flutter app.

- It states every decision that holds as one rule with its `AD-n`. The ADRs in `docs/adr/` stay as the place for reasons
  and evidence, and the rule links to them. A new decision gets an `AD-n`, and an ADR only when its reasons need room.
- `AD-1` to `AD-7` are written as ADR-0001 and ADR-0002 have changed them. ADR-0003 becomes `AD-8`. The app's decisions
  follow: layers, controllers, windows, strings.
- The patterns `P-1` to `P-9` move to `project-context.md`, where most of them already stand, and keep their numbers
  there.

**Design rules:** the jj version is corrected in the rules and in the two cards. Two decisions of Ralph's that so far
stand elsewhere are added:

- Windows and dialogs behave as a Mac user expects, also where an earlier decision said otherwise (2026-12-10).
- A text is short, true and whole, and it goes when it is no longer true. That comes before a layout that stands still
  (2026-12-17).

The history stays in the file, because the design system's own procedure writes there. Reviewers read only named
sections.

**Glossary:** one table with the columns term, meaning, name in the code (only where it differs), and words not to use.

- jj's word wins. jj's own glossary (`docs/glossary.md` in the jj repository at the pinned tag) defines jj's terms. Ours
  repeats a jj term only where jj has two words for one thing or where a Git user expects another word.
- Each part of Zanshin's UI has one name. Proposal for the example above: "Push window", in the code `PushWindow`, its
  content `PushSheet`, its design component `PushDialog`.
- Text that jj wrote is shown as jj wrote it.

Claude collects the terms from the app's strings, the design rules, the tickets and the code, and lists every conflict
with a proposal. Ralph decides them in one round.

**`CLAUDE.md`** is loaded into every session and repeats some rules of `project-context.md`. This design changes only
the two places that Story 14.16 names and the pointer to the gate rule, which moves (part 4). For the repeated rules
Ralph gets a proposal together with the list of changes.

### 2. Sofia checks the ticket first

Two settings files are added.

`_bmad/custom/rules.toml` tells BMad's agents (Sofia, Sally, Winston and the others) that the list at the top of
`project-context.md` names the standing documents, that the design rules take the place of BMad's `DESIGN.md` and
`EXPERIENCE.md`, and that a decision which changes a document is written there and never only in a ticket.

`_bmad/custom/bmad-agent-po.toml` adds seven questions to Sofia's check of a ticket:

1. **Architecture.** Does the ticket agree with the architecture document? Which `AD-n` and which layers does it touch?
   A new dependency, layer, shared state, file format or public API without a decision is a finding.
2. **Reuse.** What in the code or the design system does this job already? A second version without a reason is a
   finding.
3. **Same rule elsewhere.** Where else does the ticket's rule apply: the same control, text, window or kind of error?
   The ticket covers each place or says why not.
4. **Design.** Does a ticket with visible parts name the cards of every component it touches, in `References` and in
   `context:`? Do its criteria name the states, the keyboard and VoiceOver where these change?
5. **Terms.** Is each thing named as in the glossary? Does each quoted UI text follow the wording rules? A missing term
   becomes a question to Ralph with a proposal.
6. **Broken rule.** Which written rule does a bug break? If there is none, the ticket adds the rule to a document or
   adds a test. This is how a finding from Ralph's app check is kept from coming back.
7. **Size.** Does the ticket hold two outcomes that can each be built, checked and used without the other? Then it is
   two tickets. Will it change more than about 500 lines without tests? Then Sofia proposes a split or says why it
   stays whole. She never splits by layer (first Rust, then the UI) or in a way that leaves something broken in between.

Question 7 also balances question 3, which makes tickets larger: the first ticket sets the rule and covers its main
place, a second one covers the others. 500 lines is BMad's own number for what one session holds. A split means a new
ticket, so Ralph decides it when he approves the story. A run never splits: nobody is there to approve the cut, and BMad
builds a ticket as one goal however large it is.

Fresh subagents run that check, and they do not see `rules.toml`. So each question must name its documents by path, and
the sentence about `DESIGN.md` must also stand in BMad's checks for a ticket and for an epic's set of tickets.

BMad runs the check after the user's approval. A `refine_before` text moves it: Sofia checks her draft before Ralph sees
it and shows him the ticket together with what the check changed. After his approval she checks again only if the ticket
changed.

A ticket that needs a decision no document holds is not refined yet. Sofia says which decision is missing and who
settles it: clickable mock-ups or Sally for design, Winston for architecture. The answer goes into the document first.

In the loop's preflight, a story that is not refined there (refined earlier, or marked `refine = false`) gets the same
check, and Ralph settles its findings before the loop starts.

### 3. Two more reviewers

`_bmad/custom/bmad-build-auto.toml` adds two entries to BMad's thorough reviewers. The four shipped ones stay.

**Project rules**, for every change. It reads `project-context.md`, the architecture document and the glossary in full,
then the diff and the code around it. It looks for:

- a broken rule, a crossed layer, a contradiction to an `AD-n`;
- a second version of something that exists (helper, widget, text, test fixture), with the path of the first;
- a name in code, logs or documents that the glossary rules out;
- a change of behaviour without a test that fails without it.

**Design and wording**, only when the diff touches `app/lib/`, `app/widgetbook/`, `packages/zanshin_ui/`, an `.arb` file
or the design system. It reads the sections Content fundamentals, Visual foundations, Control states, Windows, and Menu
bar & shortcuts of the design rules, further sections that match the change, the cards of the touched components, and
the glossary. It looks for:

- a fixed value where a token exists, or a hand-made control where a `Zs` control exists;
- missing states (hover, focus, disabled, inactive window), missing keyboard or VoiceOver access;
- text that breaks the wording rules or the glossary;
- a window or dialog that does not behave as on a Mac;
- when the change adds or alters a rule: neighbouring places that still follow the old one.

**For both:** a finding must name the rule with its document and section, the place in the diff, and what goes wrong for
the user or the next developer. Without all three it is not reported. Apart from the neighbouring places above, they
look at what the diff adds or changes and leave older code alone. A statement in a document that the code disproves is a
finding too, with the corrected text.

### 4. The loop

**One file for a run's rules.** `.claude/skills/story-loop/run-rules.md` holds:

- the gate rule;
- what a run writes down for the witness rule (the rule itself stands in the Testing Rules of `project-context.md`);
- the standing sentences of today's story prompt: no ledger, matching the jj CLI is decided, design-system changes go to
  the files in the repository;
- background work, the visual check and what happens with the findings of our two reviewers (all below).

The loop's prompts name this file instead of quoting it, the resume prompt too. A setting in `bmad-build-auto.toml`
replaces today's copying: a run whose prompt names the file reads it first, follows it, and lists it in the plan's
`context:` for the implementing subagent. A run outside a loop gets no such prompt and keeps the full gate. The fix-up
run keeps it as well.

**The closing run fixes what our reviewers find.** When a confirmed finding needs more than a trivial fix, BMad throws
the code away and builds it again, up to five times, and then blocks the story. In Epic 14 a rebuild happened in 3 of
116 plans. Two reviewers that look for duplicates and missing states could make it common. So in a story run such a
finding is deferred with its rule, its place and what the fix must do, and the closing run fixes it. Findings of BMad's
own reviewers are sorted as before, and so is everything in a closing run. Where two of our rules contradict each other,
the finding is deferred and Ralph decides. BMad has no setting for this, so the rules file must say that it overrides
the sorting in step 4 of `bmad-build-auto`.

**Plans name what applies.** The same settings file tells the run to list `project-context.md`, the architecture
document, the glossary and, for visible changes, the cards of the touched components in `context:`.

**Runs may work in the background** (Ralph, 2026-12-18). The old ban said that a background step stalls a run. A test on
the same day showed otherwise: a subagent that had ended its turn was woken when its background command finished. So:

- A run may start what must keep running while it works, and may wait for long commands in the background.
- It launches subagents as BMad says: all of a step in one message, and it waits for them. Where Claude Code runs one in
  the background by itself, such as a resumed implementing subagent, the run waits for its report. BMad's sentence that
  nothing can wake a run does not hold here.
- Of Zanshin it starts only the catalogue, never the app itself: the app writes into Ralph's real window frames and
  settings. The catalogue saves its windows under names of its own.
- It must stop what it started before it gives its report. In the test a forgotten process kept running and woke the
  subagent again after its report. A second report does not reach the loop.
- The loop gets a notice when a run only waits for its own background work. That notice is not the end of the run; the
  loop waits for the run's report.

**Visual check, twice.**

1. Each run looks at its own visible changes before it finishes. It starts the catalogue, opens the touched use cases in
   light and dark, compares them with the design cards as `project-context.md` describes, and fixes what is wrong. It
   lists the use cases under `## Auto Run Result`.
2. Before the gate, the loop's own session opens all listed use cases once more. It did not write the code, and a later
   story may have changed the same place. It takes the screenshots for the report and compares them with the cards.
3. Where a picture differs from the card or breaks a rule, one repair run fixes it, with the closing-run prompt. The
   loop looks at those places again. What is still wrong goes to Ralph, and so does every question of taste.
4. What shows only in the whole app goes on Ralph's list, as today.

**The design system is published automatically** (Ralph, 2026-12-18). Runs change only the files in the repository.
After the green gate and the books, the loop compares these files with the published state and publishes what changed,
with parts A and B of the skill `design-artifacts` and its check of the bundle. In a session with Ralph, Claude does the
same after the commit that changes the design system. This holds while both artifacts are private to Ralph, as they are
today. A failed check or a refused publish goes into the report and stops nothing.

**Smaller gaps:**

- `done_checkpoint` on a story makes it the last one of the loop. A story with `plan_checkpoint` must be refined in the
  preflight at the latest; Ralph's approval there is the approval BMad asks for. No ticket uses either today.
- When a loop finishes the last open ticket of an epic, the report proposes BMad's retrospective.
- The report leaves out the warning `oversized`. By estimate, most plans would be too long even without the copied
  rules. In its place the report gives the size of each story: changed lines without tests and generated files.
- `story-builder.md` names `built` and `blocked` as final states, as BMad 7 does.

### 5. A test for the mechanical wording rules

A new story in Epic 14, made with Sofia, adds a test over the app's strings (`app_en.arb` and `zs_en.arb`). It fails on
`...` instead of `…`, straight quotes and apostrophes, `!`, "please", "we" and emoji. An exception needs a key and a
reason, for example for text in jj's own words. Today 31 strings have a straight apostrophe and 26 a curly one; nothing
else would fail. The story corrects the 31, apart from exceptions. Terms stay with the reviewer, because jj's own words
would need too many exceptions.

### 6. BMad updates

The preflight does three things, so that we no longer rework the loop from time to time:

1. **It reads the contract.** About how a run behaves (states, blocked runs, resuming, result files) the contract is
   right. About how Zanshin works (order, closing run, gate, report) `SKILL.md` is right. `SKILL.md` drops what the
   contract says already.
2. **It tests our settings** with a small script. BMad's check (`resolve_customization.py --check`) must report no error
   and no warning for `bmad-agent-po` and `bmad-build-auto`, and every text of our settings must stand in the files BMad
   renders from them: the seven questions, both reviewers and the condition of the second one. BMad's check alone is not
   enough: in a test it did not notice a misspelled field in a reviewer's entry, and the condition was gone. A first
   version of the script did. If something is missing, the loop stops before the first story.
3. **It compares versions.** `SKILL.md` names the BMad version it was last compared with. When a newer one is installed,
   Claude compares the files the loop builds on with the old version in the plugin cache, adapts the loop together with
   Ralph, and raises the number. If the old version is gone, Claude reads the new files in full.

## Order of work

1. Glossary: collect, propose, Ralph decides.
2. `project-context.md`, architecture document, corrections in the design rules. Ralph approves the list of changes.
   Files in `design_system/` belong to the gate, so this step ends with `cargo make test`.
3. The three settings files, `run-rules.md`, the `SKILL.md` of the loop, `story-builder.md`, and the sentence on
   publishing in the skill `design-artifacts`.
4. Try the two reviewers on old changes (below) and adjust their text.
5. Trial loop: the wording story, then 14.130 and 14.131.

## How we know it works

- **Settings:** the test from part 6 passes. A first draft passed it in a scratch copy with BMad 7.2.1.
- **Reviewers on old changes:** take five finished stories whose flaw a later story repaired, with at least one each for
  controls, wording, duplicate code and windows, and two stories without a known flaw. Run both reviewers on the old
  diff, in a scratch worktree at the old commit, with the new documents. Leave out the question whether a document is
  wrong, because new documents do not fit old code. The reviewers pass when they find at least three of the five flaws
  and when no more than 6 in 10 of their findings are rejected under BMad's rules. For the four shipped reviewers it was
  57 % in Epic 14 (2,559 of 4,492).
- **Trial loop:** every plan lists `run-rules.md`, both reviewers ran where they should, the report has pictures of
  every touched use case, the full gate ran once, no process of a run is left, and the published design system matches
  the repository. The report gives time and tokens per run and, per reviewer, how many findings were kept and how many
  were rejected.
- **Afterwards** Ralph decides with these numbers whether each reviewer stays, changes or goes.

The price is one or two more subagents in every review pass, and a story has one to six passes. Sofia's check for every
ticket and the visual checks come on top. How much longer and dearer that makes a loop is not known before the trial.

## Decisions that stay with Ralph

1. The words in the glossary (step 1).
2. The list of rules that go or change (step 2). Three questions come with it:
   - Is the MCP server off, or still planned?
   - Does `CLAUDE.md` get shorter where it repeats `project-context.md`?
   - Are the app's architecture decisions right? So far they stand only in the code and in single rules.
3. Curly apostrophes in all app texts. Proposal: yes, since the design rules already ask for curly quotes.
4. After the trial: keep, change or drop each reviewer.

## Claude's calls

- Our loop stays and reads BMad's contract.
- Findings of our reviewers go to the closing run and do not rebuild a story.
- The architecture document holds the rule, an ADR holds the reasons.
- A run changes only the design rules and cards of its components and what its ticket names. Other corrections wait for
  Ralph.
- Both visual checks stay in the catalogue. The loop's own comes before the gate and gets one repair run at most.
- Automatic publishing ends when one of the two artifacts is shared with someone else.
- A story is split only while it is refined, from about 500 changed lines on, and never by layer.
- The history stays in the design rules; only the reviewers skip it.
- `project-context.md` gets a limit of 50 KB.
- Existing names in the code are not changed to fit the glossary.
- One new ticket, the wording test. The documents need none: 14.16 keeps the rest of its items.

## Left to the builder

- The exact text of the questions, reviewers and settings. The content above is fixed.
- How the glossary groups its terms, and how the architecture document is divided.
- Which old stories the reviewers are tried on.
- The form of the exceptions in the wording test.
