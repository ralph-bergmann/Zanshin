---
id: 126
type: bug
title: "A tick in the Push window changes only its own row, and a small checkbox creates a bookmark on a second remote [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R18]
after: []
refined: true
hitl: false
risk: medium
severity: P2
---

# A tick in the Push window changes only its own row, and a small checkbox creates a bookmark on a second remote [fix] [UI]

## Description

*(Added 2026-12-17, Ralph — deferred by the run of Story 14.124.)*

With two remotes, the first tick by hand takes a bookmark out of the push that the user did not touch. The window must push exactly what is ticked. A bookmark that does not exist on one of the remotes yet gets a small checkbox for that remote.

Two smaller items in the same window: two tooltips leave something out, and a "Track" chip shows that the design system no longer has.

## Reproduction

1. Choose `origin` and `upstream`. The bookmark `beta` tracks `origin`, has moved, and does not exist on `upstream`. Open the Push window and untick another row. Actual: `beta` loses its tick and leaves the command, its row shows jj's refusal and a "Track beta@upstream" chip, and the rows below move down by 93 px. Expected: `beta` stays as it was.
2. Choose only `upstream`. Actual: `beta` cannot be ticked; its row shows the same refusal. Expected: it can be ticked, and the push creates it there.
3. Point at *Tracked* and *All*. Actual: "Every bookmark … that has something to send". Both leave out the bookmarks deleted here. Expected: the tooltips say so.
4. Have an untracked bookmark that is conflicted on the remote. Actual: its row offers "Track", which makes the local bookmark conflicted too. Expected: it offers "Fetch", which ends the conflict.

## Cause Hypothesis

1. The modes push `beta` to `origin` only. A choice by hand names it for both remotes, and jj refuses to create a named bookmark on a remote once it tracks another one. The window knows only one push command, so it takes the bookmark out.
2. The same rule of jj.
3. The texts are older than the rule they leave out.
4. The bridge does not say how the two bookmarks relate, and the window then shows jj's own hint.

Seen in the running app and with jj 0.48.0 in throwaway repositories on 2026-12-17.

## Acceptance Criteria

A *second remote* is a chosen remote where a row's bookmark or tag does not exist yet, while the same row has something to send to another chosen remote that has it.

**Small checkbox**

- **BUG-01 — Place:** The line of a second remote shall start with a small checkbox.
- **BUG-02 — Off at first:** The small checkbox shall be on only if the chosen mode or the user creates the bookmark or tag on that remote.
- **BUG-03 — Text:** The right end of that line shall show the text and the tooltip of the table *Texts*.
- **BUG-04 — Tick:** WHEN the user ticks the small checkbox, the row's checkbox shall be ticked too.
- **BUG-05 — Untick the row:** WHEN the user unticks the row, its small checkboxes shall turn off.
- **BUG-06 — Refused row:** WHILE a row cannot be ticked, its small checkbox shall be off and disabled.
- **BUG-07 — One checkbox is enough:** IF no chosen remote is a second remote, THEN the row's checkbox shall create the bookmark or tag wherever it is new.
- **BUG-08 — Preview:** WHILE the dry runs are out, the line shall keep the place of the small checkbox free.
- **BUG-09 — Keyboard:** The small checkbox shall be the next Tab stop after the row's checkbox and toggle with Space.
- **BUG-10 — VoiceOver:** VoiceOver shall read the small checkbox with the bookmark, the remote, its state and the text at the right.

**Other rows**

- **BUG-11 — Only its own row:** WHEN the user changes a checkbox, every checkbox of the other rows shall keep its state.
- **BUG-12 — Rows stay:** WHEN the user changes a checkbox, every row shall keep its place.
- **BUG-13 — Other remotes:** WHEN the user chooses other remotes, no small checkbox shall turn on for a remote the bookmark was not picked for.
- **BUG-14 — Left over:** IF a row was not picked for any remote that is still chosen, THEN its checkbox shall turn off.

**Push**

- **BUG-15 — Track first:** WHEN a push creates a bookmark or tag that tracks another remote, the window shall track it on the new remote first.
- **BUG-16 — No needless track:** The window shall run no track command for a bookmark or tag that exists on no remote yet.
- **BUG-17 — One push per set:** WHEN ticked rows go to different sets of remotes, the window shall run one `jj git push` for each set.
- **BUG-18 — Footer:** The footer shall show every command of the push in the order in which they run.
- **BUG-19 — Check:** The dry-run check and the notes about signing shall cover every push the footer shows.
- **BUG-20 — Stop at a failure:** IF a push does not succeed in full, THEN the window shall not run the next one.
- **BUG-21 — Result:** IF one of several pushes fails or is stopped, THEN the window shall show for each ticked row and remote whether it was pushed.
- **BUG-22 — Again:** WHEN the user pushes again or presses Retry after that, the window shall send only what was not pushed.
- **BUG-23 — Leaving:** The sheet that asks before the project closes shall show and stop the pushes as one push.

**After the push**

- **BUG-24 — Toast:** The toast shall name each bookmark and tag only with the remotes it was pushed to.
- **BUG-25 — Undo:** WHEN the user clicks Undo in that toast, Zanshin shall undo every push of that click.
- **BUG-26 — Redo:** WHEN the user then clicks Redo, Zanshin shall bring back every push that Undo took back.

**Texts**

- **BUG-27 — Not sent:** WHILE a mode leaves a ticked row out on a remote that has an older state of it, that line shall read "not sent".
- **BUG-28 — Tooltips:** The tooltips of *Tracked* and *All* shall read as the table *Texts* says.
- **BUG-29 — Conflicted remote:** WHILE an untracked bookmark or tag is conflicted on a chosen remote, its row shall show the sentence of the table *Texts*.
- **BUG-30 — Fetch:** That row shall offer a "Fetch" chip that fetches from that remote and reads the window's rows again.
- **BUG-31 — No Track chip:** No row shall show a "Track" chip, jj's "Refusing to create new remote …" or "Push to one remote at a time".

**Design system and tests**

- **BUG-32 — Design system:** The design system's files shall show and describe the window as the app has it.
- **BUG-33 — Regression tests:** WHEN the test suite runs, new regression tests shall fail without the fix and pass across affected cases.
- **BUG-34 — No-change proof:** IF a reproduction passes on current code, THEN the implementer shall record proof in the run's result.

### Texts

| Where | Text |
| --- | --- |
| Small checkbox off | will not be pushed |
| its tooltip | beta isn't on upstream yet, and jj doesn't create it there by itself. Tick the box to create it. |
| Small checkbox on | will create a new bookmark (for a tag: will create a new tag) |
| its tooltip | Push creates beta on upstream. From then on jj git push keeps it up to date there too. · `jj bookmark track beta@upstream` (the command only if the footer shows it) |
| *Tracked* | Every bookmark you track that has something to send, except the ones you deleted here — on any branch, not only up to @. |
| *All* | Every bookmark that has something to send, except the ones you deleted here — new ones too, jj tracks them. |
| Conflicted on the remote, untracked | origin's fix moved two ways since your last fetch. Fetching brings it up to date. |

With tags in the window, the tooltips of the modes read "bookmark or tag", as today.

## Invariants & Boundaries

- Must not change: what the four modes push, and their commands.
- Must not change: a push with one set of remotes stays one `jj git push`.
- Must not change: a row that is behind or diverged, the "Allow" chips, and the line of a deleted bookmark.
- Must not change: tracking a bookmark of the same name that the user does not track yet, when it is equal or older on the remote.
- Accepted: Undo takes back the pushes, not the tracking, as today. It does not remove anything from the remote; jj's warning stays.
- Accepted: "not sent" (BUG-27) goes with the first tick by hand, because the row then goes to both remotes. jj creates nothing new there.
- Accepted: beside a long remote name the text at the right can stand on a row of its own.
- Out of scope: a checkbox for every remote. Only a second remote gets one.
- Design changes go to the files in the repo only; publishing to claude.ai is Ralph's.

## Verification

`beta` tracks `origin`, has moved, and is new on `upstream`. `docs` and `main` are on both and have moved. Both remotes are chosen and are jj's defaults.

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| BUG-01, 02, 03 | The window opens | Small checkbox off, "will not be pushed"; command `jj git push` | Widget test, seen failing first |
| BUG-11, 12, 17, 18 | Untick `docs` | `beta` ticked, its small checkbox off, no row moved; `jj git push --bookmark main`, then `jj git push --remote origin --bookmark beta` | Widget test, seen failing first |
| BUG-04, 15 | Then tick the small checkbox | `jj bookmark track beta@upstream`, then `jj git push --bookmark beta --bookmark main` | Widget test, seen failing first |
| BUG-02, 11 | *All*, then untick `docs` | `--all` with the small checkbox on; it stays on after the tick | Widget test, seen failing first |
| BUG-05, 04 | Untick `beta`, then tick its small checkbox | Both off, then both on | Widget test |
| BUG-06 | `beta`'s commit has no description; then Allow, then take it back | Disabled, enabled, off and disabled | Widget test |
| BUG-07, 16 | Only `upstream` chosen; `beta` up to date on `origin`; a bookmark that is on no remote | One checkbox each; a track line for the first two, none for the third | Widget test, seen failing first |
| BUG-13, 14 | Tick by hand with the small checkbox off, turn `origin` off, then on again | `beta` unticked; it is never created on `upstream` | Widget test |
| BUG-08, 09, 10 | Early rows, then the dry runs' rows; Tab and Space; semantics | No id moves; each control is reached and read | Widget test |
| BUG-15, 16, 17 | Bookmark and tag; jj's refusal, the track commands and both pushes | The remotes hold exactly what was ticked | Test against a real worker |
| BUG-19 | jj refuses the dry run of the second push | Push is off, and the footer shows the reason | Widget test |
| BUG-20, 21, 22 | The first push fails; the second fails; Stop during the second; then push again | The result per row and remote; the second click sends only the rest | Model and widget test |
| BUG-23 | Close the project while the second push runs: wait, stop, Retry | One entry in the sheet; it ends when the last push ends | Model test |
| BUG-24, 25, 26 | Two pushes, then Undo, then Redo | No name beside a remote it did not go to; both pushes undone, both brought back | Widget test and a test against a real worker |
| BUG-27 | A bookmark on both remotes that `jj git push` sends to one of them | "not sent" on the other line | Widget test, seen failing first |
| BUG-28 | With bookmarks only, and with tags | The words of the table | Widget test, seen failing first |
| BUG-29, 30, 31 | An untracked conflicted bookmark and tag on `upstream` | The sentence and "Fetch"; `jj git fetch --remote upstream` runs | Widget test, seen failing first |
| BUG-32 | The changed design files | As in the app | Render checks and bundle check in the repo |

Verify: in a repository with two remotes, nothing reaches a remote that is not ticked for it, and no click on one row changes another.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R18
- source — `deferred:` in the plan of Story 14.124
- design — _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md

## Notes

- Decision: 2026-12-17 (Ralph) — one ticket for the three items.
- Decision: 2026-12-17 (Ralph) — the second remote's line gets a small checkbox, off at first, with a text at the right and an explanation in its tooltip. Chosen over a sentence in the row, over a hint beside the line, and over creating the bookmark without asking.
- Decision: 2026-12-17 (Ralph) — with the small checkbox off and a choice by hand, the window runs two pushes, and Undo takes back both.
- Decision: 2026-12-17 (Ralph) — Fetch instead of Track for an untracked bookmark that is conflicted on the remote.
- Decision: 2026-12-17 (Ralph) — a bookmark that is on both remotes goes to both after the first tick by hand, also where the mode sent it to one only; before that the other line says "not sent".
- Decision: 2026-12-17 (Ralph) — risk medium: one click can now run two pushes.
- jj's rule (`../jj` v0.48.0, `cli/src/commands/git/push.rs`, the `--bookmark` arm): `allow_new` is false once the bookmark tracks any remote, also one that is not chosen. `jj git push --help` says it too: a bookmark that isn't tracking anything yet is tracked automatically. Tags have the same rule.
- Tried with jj 0.48.0 in throwaway repositories on 2026-12-17: `jj bookmark track beta@upstream` works before the bookmark exists there ("not created yet"), and the push by name then goes through for both remotes; the same with `jj tag track`. For a bookmark that is untracked on `origin` and new on `upstream`, both must be tracked first. `beta` up to date on `origin` is no error ("already matches").
- No single command sends `beta` to `origin` and the rest to both. `--tracked` refuses `--bookmark` beside it. `--bookmark main -r beta` works, but also pushes a bookmark that is not ticked and stands on the same commit.
- Two `jj undo` take back two pushes, two `jj redo` bring them back.
- A conflicted untracked `fix@origin`: `jj bookmark track` made the local `fix` a three-way conflict, `jj git fetch` ended the conflict.
- `remotes.upstream.auto-track-bookmarks` makes a new bookmark track `upstream` before it exists there. jj then refuses to create it on `origin` by name; BUG-07 and BUG-15 cover this.
- Code: `_toCustom`, `explicitRefusalOf`, `splitOf`, `tracks`, `_dryRun`, `_requestOf`, `push`, `replanFailed` (`app/lib/src/features/sync/push_sheet_model.dart`); `_remoteLines`, `_fixFor` (`push_sheet.dart`); `_pushedEntry`, `_undo`, `_pushedText` (`sync_model.dart`). `dryRunTracking` already plans a push after a track. What nothing uses afterwards goes, the strings too.
- BUG-17, BUG-18: the rule for `--remote` stays: jj's default remotes need no flag, any other set is named. A push without `--remote` checks the defaults first; check them before the first push runs.
- BUG-29, BUG-30: the bridge leaves `untracked` empty for this case (`refused_update` in `crates/zanshin-jj/src/push.rs`). The sentence is `pushHelpRemoteConflicted`. The tracked case keeps jj's words and its `jj git fetch`.
- The design system's card "Two remotes, by hand" shows `feature/ZAN-412_swipe` pushed to both with one command. jj refuses that one; the card must follow this ticket.
- Mock-up of the window: shown in the session on 2026-12-17, not in the repo. The small checkbox is the design system's 13 px one, left of the remote's name; the line is dimmed while it is off.
