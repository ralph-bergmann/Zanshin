---
type: epic
title: "Every finding of the code review of 2026-11-30 that reproduces is fixed, with a witness at the level of the defect"
parent: initiative-zanshin
covers: []
sources:
  - _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md
companions: []
after: []
risk: high
---

# Findings of the code review of 2026-11-30

## Description

The code review of 2026-11-30 (Claude, at Ralph's request) found defects, drift from the jj CLI,
duplicated code and tests that cannot fail on what they are named for. This epic fixes what
reproduces, checks it with a witness at the level of the defect, and then reshapes the code without
changing behavior. The finding ids in the entries (A1, G2, J1, …) are the report's.

Eight reviewers read the code. A second pass of five (report §9; findings N1–N9) and a third of seven (report §10; findings D1–D43) read what the first left out, except the tests. A pilot of four reviewers then read 444 tests of the UI and the 511 scenarios of the parity oracle, about 21,000 of 204,000 test lines (report §11; findings T1–T25). Three more then read the tests of the inspector, of graph actions with drag and toasts, and of the rail panels with Projects: about 640 tests in 20,000 lines (report §12; findings T26–T56, and P1–P11 for what they noticed in the product). Nothing was built or run, and no finding was reproduced. The report marks each finding as read by Claude, read in part, or reported by a reviewer only. A `[fix]` story therefore starts by reproducing each finding it owns, in a test where possible. A finding that does not reproduce gets no fix; it is closed in the ledger with the reason.

## Outcome

Ralph's everyday paths (closing a project, pushing, Settings) do what the jj CLI does, and a later
change that breaks them turns a test red.

## Requirements

- R1 (report §2.4): jj read side behaves like the CLI. Five places where `zanshin-jj` keeps its own copy of something the CLI builds once, and the copies drifted (report §2.4).
- R2 (report §2.4): jj write verbs behave like the CLI. Four small differences from `jj` in the write path; none changes repository data (report §2.4).
- R3 (report §2.1, §10.4): Closing a project, cloning and the menu do not wait on the network or act on the wrong window. Closing or switching a project waits for the old repository's fetch, poll or push, and nothing cancels it (A1, rated high). Two findings of the third pass in the Projects window (D22, D23, report §10.4).
- R4 (report §2.2): Graph — scroll, drag and reload do not cross. Six findings where scroll, drag and reload reactions meet in `_CanvasController` and `GraphViewModel` (report §2.2).
- R5 (report §2.3): Inspector — what is shown is what is sent. Nine findings in the inspector, the diff and the search (report §2.3), and one of the second pass (N3, report §9.2).
- R6 (report §2.6): Zs controls and the window chrome — keyboard, focus and hover. Six findings in `packages/zanshin_ui` and the runner (report §2.6), and four of the second pass (N6–N9, report §9.2).
- R7 (report §2.5): Bridge and FFI — close order, guards and what the log says. Eight low-severity findings in `packages/zanshin_core` and `crates/zanshin-ffi` (report §2.5), and five of the third pass (D1–D3, D5, D6, report §10.2).
- R8 (report §2.7): The gate sees the lint plugin, Swift and new advisories. Four inputs the gate plan does not see (report §2.7).
- R9 (report §5): Rust edition 2024, and lints that check the `unsafe` and panic rules. The workspace is on edition 2021 with Rust 1.99.1, with no recorded reason.
- R10 (report §3): `zanshin-ffi` — one call shell, one request reader, smaller files. Three five-line patterns repeat 73 to 115 times, and `envelope.rs` and `repo.rs` hold several jobs each (report §3).
- R11 (report §3): `zanshin-jj` — `repo.rs` and `config.rs` split, shared helpers. `repo.rs` has 6,023 lines and `config.rs` 5,089; the same error mappers and verb tails exist in up to eight modules (report §3).
- R12 (report §3): `zanshin_core` — a verb is written in fewer places. A verb is spelled in six places for about 100 verbs: adapter, command class, switch arm, handler, `ZanshinWorker.verb` and `RepoHandle.verb` (report §3).
- R13 (report §3): The app's largest files split; shared helpers in one place. `graph_inspector.dart` has 6,886 lines; eight more files in `app/lib` have more than 1,800.
- R14 (report): Measure, then cut rebuilds, copies and discarded work. The report lists performance findings (§4); none was measured.
- R15 (report §3): `zanshin_ui` — token tables from the DS, duplicate state machines merged. `zs_colors.dart` writes each of 156 tokens about nine times by hand; the menu session and the resize drag exist twice (report §3).
- R16 (report §6): The documents say what the code does. `project-context.md` is the binding rule file and describes things that do not exist; at 998 lines it no longer fits one read (report §6).
- R17 (report §9.2): Card, bookmark and ref actions reach the commit the user picked. Four findings of the second pass where an action names its target by something that can mean another commit (report §9.2): typed text the backend reads as an id (N1), a commit id the pre-verb snapshot has just replaced (N2), the first shown ancestor in place of the parent (N4), a symbol jj resolves as a tag first (N5).
- R18 (report §10.4): Push sheet — Allow, rename and keys work. Six findings in `push_sheet.dart` (D16–D21, report §10.4).
- R19 (report §10.3): Rail panels — flyout, bookmark rows, undo timeline and shell widths. Nine findings in the floating shell, the bookmark and tag lists and the undo timeline (D7–D15, report §10.3).
- R20 (report §10.5): Settings — what a page writes is what jj reads. Eleven findings in the Settings pages and the boot splash (D24–D34, report §10.5).
- R21 (report §10.6): The parity oracle compares what its scenarios claim. The oracle's machinery has no fault that makes a scenario pass by construction, but its captured state leaves out what some scenarios are named for (D35–D43, report §10.6).
- R22 (report §11.3 and §11.4): Tests fail on what their names claim. The pilot and the round after it found tests that cannot fail on what they are named for, and helpers that measure a stand-in for the thing asserted (T15–T19, report §11.3 and §11.4; T49–T56, report §12.4).
- R23 (report §12.8): Mutation testing of `zanshin-jj`, on demand. About 80,000 lines of Rust tests are unread (report §12.8).
- R24 (report §11.6): Stand-ins are checked against the real thing; one fixture repository like a real one. A stand-in with a rule of its own hid five of the 26 known defects the pilot looked at and eight of the 31 of the round after it (report §11.6, §12.5), and nearly every UI fixture has key, change id and commit id equal (T12, T46).

## Constraints

- C1: **Reproduce first** (above).
- C2: **The witness runs at the level of the defect.** The pilot on the tests looked at 26 known defects: 13 had no test, and 9 passed a test that ran against a stand-in or checked something next to the defect (report §11.6). A witness for a defect in a widget taps or types into the control in a widget test and reads the control. A witness for what jj reads, writes or refuses runs against a real worker or the oracle. A stand-in the witness leans on gets the real thing's rule in the same story (report §11.3); the stories below name theirs. A stand-in that has a conformance test (`app/test/conformance/`) also gets the case for that correction in the same story, seen failing against the old stand-in first. Since 2026-12-01 the rule also stands in `project-context.md` (Testing Rules), and `/story-loop` sends it with every story run.
- C3: **CLI parity is decided.** A finding whose fix is to match the CLI's observable behaviour (J1–J3, J5–J9) needs no decision from Ralph: fix it. Each gets a scenario in the parity oracle (`crates/zanshin-parity/tests/oracle/scenarios.rs`) where the oracle can see it.
- C4: **Measure before optimising.** No performance finding of the report was measured. 14.14 measures first and drops what does not show.
- C5: **`[refactor]` stories change no behaviour**, as in Epics 12 and 13. Existing tests change only where a symbol is renamed or a file moves.
- C6: **The gate** is the definition of done for every story, as always.

## Done when

- Every finding a `[fix]` entry owns is reproduced and fixed, or closed with the reason it did not reproduce.
- `[refactor]` entries changed no behavior: existing tests change only where a symbol is renamed or a file moves.
- `cargo make mutants` and the conformance tests of the stand-ins exist and can be run again.
- `cargo make test` is green.

## Boundaries

- Tags in the entry titles: `[fix]`: the story changes behaviour. `[refactor]`: the story moves code and changes no behaviour. `[docs]`: documents and comments only. `[test]`: tests, test helpers and test tooling only. `[UI]`: the change touches widgets, so the story checks the touched windows in the running catalogue or app.
- Not in this epic: the unread tests (report §12.8), and the design questions the report lists in §10.7.

## References

- parent — _bmad-output/initiative-zanshin/initiative-zanshin.md
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md
- companion — _bmad-output/initiative-zanshin/archive-v6/epics.md, Epic 14 (the v6 text, unchanged)

## Notes

- Decision: 2026-11-30 — 14.a: Copying several diff lines keeps the line breaks. In side by side only the side the selection started on is copied.
- Decision: 2026-11-30 — 14.b: One sweep: story and epic references (3,316 comment lines) leave the comments, the schema and the ARB descriptions, and the 555 comment lines that cite jj v0.46.0 get the pinned tag.
- Decision: 2026-11-30 — 14.c: The graph shows a failed watcher with its stale notice, for now. Before it is built, Ralph sees in the design how the graph shows it, with the failure simulated: the real error will probably never occur, so a simulation is the only way to see it.
- Decision: 2026-11-30 — 14.d: Closing Projects during a clone asks. The sheet also offers to close the window by itself once the clone is done.
- Decision: 2026-12-09 — 14.d changed (Ralph): the close sheet during a clone takes the buttons of Story 14.71's sheet, "Cancel", "Stop and Close", "Wait and Close" (the default), because "Stop Clone" does not say whether the window closes; a failure while waiting shows in the same sheet. Story 14.26 builds it, together with the quit sheet.
- Decision: 2026-11-30 — 14.e: Both steps: after the handle-scoped worker methods are folded into `RepoHandle`, one table-driven `HandleRequestCommand` replaces the per-verb command classes. The rule on the sealed `WorkerCommand` hierarchy changes with it.
- Decision: 2026-11-30 — 14.f: The naming rule changes to "the jj command path, verbatim". No export is renamed.
- Decision: 2026-11-30 — 14.g: `crates/zanshin-jj/src/cancel.rs` becomes an allowed place for `unsafe`. `Isolate.run` in the minimap and the router gets no exception yet: first a benchmark of `Isolate.run` against a long-lived helper isolate, if one can be built (14.14).
- Decision: 2026-12-01 — 14.h: The menu of an immutable card reads "Immutable · ‹reason›", as Story 10.15 and the design system say (T2).
- Decision: 2026-12-01 — 14.i: The conflict glyph of file and folder rows and the Conflict flag in the inspector's header use the `conflict` token, as the design system does (T37).
- Decision: 2026-12-01 — 14.j: jj's rule stays: a name that is a tag and a bookmark means the tag. Settings and the bookmark row show a hint when a tag has the bookmark's name (D31, N5).
- Decision: 2026-12-01 — 14.k: Mutation testing of the Rust code is measured once, and built so that it can be run again when needed: a `cargo make` task like the ones the repo has, no throwaway code (14.23).
- Decision: 2026-12-02 — 14.k narrowed: 14.23 builds the task and mutates a sample of three to five verb modules with an estimate of the full run. The full run of `zanshin-jj` is Ralph's, later; its findings get a story of their own.
- Decision: 2026-12-01 — 14.l: A bookmark on a divergent change behaves as a jj CLI user expects: the row acts on the commit the bookmark points at, as `jj new <bookmark>` does (P11). Story 10.14 (f) said "the first of its commits in the layout"; that was Claude's proposal.
- Decision: 2026-12-01 — 14.m: The splash stays for at least 1 s, as the spec says; the code has 3 s.
- Decision: 2026-12-01 — 14.n: Whether an Allow in the push sheet can be taken back is decided when 14.18 is scheduled. Claude first shows Ralph in the design what the case is; he has not met it.
- Decision: 2026-12-01 — 14.o: A verb that changes nothing shows the CLI's wording for that verb, for example "No bookmarks to update." for `jj bookmark move`.
- Decision: 2026-12-01 — tickets.toml lists the entries in the recommended order of 2026-12-01 (archive-v6/sprint-status.yaml, "Was als Nächstes kommt"); `after` holds only the stories named there as "Braucht". The epic's sequencing: 14.1–14.8 and 14.17–14.21 are fixes and independent of each other; 14.3 first, because it holds the one finding rated high, then 14.18 and 14.20, whose findings block everyday paths (pushing a change without a description, saving a name with a bracket). 14.9 before 14.10 and 14.11 (the edition changes the code they move). 14.13 after 14.4, 14.5 and 14.17–14.19, so the fixes land in the files before they are split. 14.14's benchmark before 14.16 writes the `Isolate.run` rule (decision 14.g); the rest of 14.16 can run at any time. 14.21 before the 14.1 and 14.2 scenarios, so they are written with an expected outcome. 14.22 after 14.3, 14.4, 14.5 and 14.17–14.20, so it does not rewrite a test a fix is about to change. 14.23 before 14.10 and 14.11: their refactorings lean on the Rust tests, so it helps to know first what those tests miss. 14.24 after 14.3, 14.18 and 14.20, whose stand-ins it checks first, and before 14.4, 14.5, 14.17 and 14.19, which use its fixture repository.
- Decision: 2026-12-01 — there is no ledger any more (`deferred-work.md` is in tag `v6-final`). Where an entry or this file says "the ledger", record it in the plan instead: a finding that does not reproduce goes into `## Auto Run Result` with its reason; a defect or a result for later goes into the plan's `deferred:` list, which the story loop turns into a note on a later ticket or a question for Ralph. The parity oracle's own ledger (`crates/zanshin-parity/tests/oracle/ledger.rs`) is code and stays.
- Decision: 2026-12-01 — design round on 14.c, 14.j and 14.n (Ralph picked Claude's proposal A on all three; mockups in the session, not in the DS yet — each story updates the DS card through `design-artifacts`):
  - 14.c: a failed watcher shows in the stale notice's slot as a pill of its own: the `--warn` mark, "The graph may be out of date · live updates missed a change", the watcher's message as the sentence's tooltip, and a quiet "Reload" button that runs the existing Reload (⌘R). The watcher keeps running after the error, so Reload helps. The pill goes on the next watcher event or after a successful Reload. When the working copy is stale too, the stale notice wins the slot. The project capsule's status dot does not change.
  - 14.j: a bookmark row whose name a tag also has (or `name@remote`) shows the `tag` glyph in `--warn` at its end, without changing the row's height, with the tooltip "A tag is named ‹name› too. jj reads the name as the tag, so New change here starts on the tag's commit, ‹change id›." VoiceOver reads that sentence with the row. A bookmark chip on the Immutable page shows the same glyph before its ✕, with the tooltip "A tag is named ‹name› too. jj reads present(‹name›) as the tag."
  - 14.n: the Allow chip stays after it is tapped, in its on state; tapping it again takes the Allow back. One flag covers every commit, so this turns it off in every row: the refusal comes back, a checkbox that only the Allow made available turns off and is disabled again, and the flag leaves the command.
- Decision: 2026-12-10 — windows and dialogs behave as a Mac user expects them to (order, focus, modality, titles), whatever an earlier decision of this epic said. Where an earlier decision differs, the story that meets it follows the Mac way and records the change (Ralph).
- Dropped: 2026-12-12 — Story 14.80 (Cancel after the clone ended while the open sheet asked): no project opens after Cancel, as today. Cancel means that nothing changes; the cloned project is in the list (Ralph).
