---
id: 130
type: bug
title: "A failed fetch's or push's toast shows git's reason, and jj's texts have no empty line before a hint [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R18]
context:
  - _bmad-output/project-context.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/Notifications.prompt.md
after: []
refined: false
hitl: false
risk: low
severity: P3
---

# A failed fetch's or push's toast shows git's reason, and jj's texts have no empty line before a hint [fix] [UI]

## Description

*(Added 2026-12-18, Ralph — two leftovers of the closing run of Story 14.128.)*

1. **The toast names no reason.** When git fails a fetch, the toast says "Git process failed: External git program
   failed:". For a push it says the same after "The push failed:". git's reason, such as "Could not resolve host", shows
   only in the tooltip.
2. **An empty line.** Where jj's text ends with a line break and jj adds a hint, an empty line stands between them.

Neither changes what jj does.

## Reproduction

1. Item 1, fetch: set a remote's address to `https://nowhere.invalid/a/b.git` and fetch from it.
   - **Observed:** The toast says "Git process failed: External git program failed:…".
   - **Expected:** The toast says "fatal: unable to access 'https://nowhere.invalid/a/b.git/': Could not resolve host:
     nowhere.invalid", cut where the toast ends.
2. Item 1, push: delete a bookmark that this remote has, and choose to delete it there now.
   - **Observed:** The toast says "The push failed: Git process failed: External git program failed:…".
   - **Expected:** The toast says "The push failed: fatal: unable to access …".
3. Item 2: open the project. Write `[user` into the file that `jj config path --repo` names. Do not reload. Open the
   Push window.
   - **Observed:** In its note an empty line stands between jj's message and "Check the config file: …".
   - **Expected:** The hint stands on the next line.

## Cause Hypothesis

- Item 1: the toast draws one line, and jj puts git's own lines below a line of its own. `_gitReason` in
  `sync_model.dart` already leaves jj's line out for a failed check of the remotes, but knows only the check's wording.
- Item 2: several places join jj's text and its hints without cutting the line break at the end of the text.

## Acceptance Criteria

"jj's line" stands for "Git process failed: External git program failed:".

**The toast of a failed fetch or push**

- **BUG-01 — Fetch:** WHEN git fails a fetch, the toast shall show git's first line, without jj's line.
- **BUG-02 — Push:** WHEN git fails a push, the toast shall show "The push failed: " and git's first line.
- **BUG-03 — Tooltip:** The tooltip of this toast shall show all of git's lines, also when git wrote only one.
- **BUG-04 — Notifications:** The message's row in Notifications shall show all of git's lines, without jj's line.
- **BUG-05 — git says nothing:** IF git wrote no line, THEN the toast shall show jj's line.
- **BUG-06 — Other failures:** IF the failure's text does not begin with jj's line, THEN the toast shall show it as
  today.

**Hints**

- **BUG-07 — No empty line:** WHERE the app shows jj's text with hints, no empty line shall stand before the first hint.
- **BUG-08 — Inside the text:** Line breaks inside jj's text shall stay.

**Rules and proof**

- **BUG-09 — Design rules:** The cards for the toast and for Notifications shall state BUG-01 to BUG-04 and BUG-07.
- **BUG-10 — Regression tests:** New tests shall fail without the fix and pass with it, for each case below.
- **BUG-11 — No-change proof:** IF a reproduction passes on today's code, THEN the implementer shall record the proof in
  the Notes.

## Invariants & Boundaries

- Must not change: the dialog on leaving, the Push window's note and the dialog after a failed clone. They show all lines
  and keep jj's whole text.
- Must not change: the message of a failed check of the remotes.
- Must not change: jj's and git's words. Only jj's line goes, and only in the toast, its tooltip and its row in
  Notifications.
- Out of scope: git's lines before its first `fatal:` or `error:`. Over ssh they hold the cause. jj passes them on
  separately, and Zanshin drops them, so the toast then says "fatal: Could not read from remote repository." That is
  14.143.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| BUG-01, 03, 04 | A fetch that fails with jj's line, two lines of git (`fatal: …` first) and a line break at the end | git's first line in the toast; both lines in the tooltip and in Notifications | Widget test, seen failing first |
| BUG-03 | The same with one line of git | The line in the toast and in the tooltip | Widget test, seen failing first |
| BUG-02, 03, 04 | The same two for a push after a delete | "The push failed: " and the same | Widget test, seen failing first |
| BUG-05 | jj's line alone | jj's line | Widget test |
| BUG-06 | A fetch refused because of the config; a push refused with a hint, because the remote has another object format | The texts as today | Widget test |
| BUG-07, 08 | A text of two lines that ends with a line break, and a hint, in each place of the Notes that can show an empty line | Three lines, none empty | One test per place, seen failing first |
| Invariant | A push of the Push window that the dialog on leaving waited for fails | The dialog shows jj's line and git's lines, the toast only git's | Widget test |
| BUG-01, 02 | A real worker, a remote that git cannot reach | The text begins with the line that the app cuts | Conformance tests, fetch and push |

Verify: after a failed fetch over https the toast names the cause without a look at the tooltip.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R18
- related — 14.128 (the dialog on leaving and the trimmed end)
- design — _bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md and
  Notifications.prompt.md
- broken rule — _bmad-output/implementation-artifacts/design_system/readme.md, "CONTENT FUNDAMENTALS": a failure says
  what failed. No document says which line of git the toast shows; BUG-09 adds that.
- architecture — _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md, AD-12

## Notes

- Decision: 2026-12-18 (Ralph) — one ticket for the two items; the lines that Zanshin drops over ssh get a ticket of
  their own (14.143).
- Item 1 was seen in the running app on 2026-12-18 (debug build, git made to fail a fetch). Item 2 was not.
- Item 1, code in `app/lib/src/features/sync/`: `_fetchFailedEntry`, `_pushFailedEntry`, `_gitReason` (`sync_model.dart`),
  `pushFailureText` (`push_outcome.dart`). Both toasts set a tooltip only for a text with a line break (`:1216`,
  `:1281`), which BUG-03 changes. The row in Notifications shows the toast's own message
  (`notifications_rail_item.dart:587`), so cutting the message to one line would lose the rest there.
- Item 1: a push toast after a git failure comes from the dialog for deleting, from a push of the Push window that the
  dialog on leaving waited for (`sync_model.dart:992`) and from a push whose project was closed. The dialog on leaving
  shows the same text, so cut it for the toast, not in the failure's reason.
- Item 1, two wordings of jj's line: `External git program failed:` (a check) and
  `Git process failed: External git program failed:` (fetch, push). A real worker's text:
  `remote_sync_conformance_test.dart` (fetch) and `push_sheet_real_worker_test.dart:405` (push).
- Tests that change: "git fails a fetch and says …" (`sync_model_test.dart:389`) and its twin for a push near `:1505`.
- Item 2, places without the cut that can show an empty line: `push_sheet.dart:460`; `push_sheet_model.dart:276`, `1457`,
  `1509`, `1511`; `sync_model.dart:1408`; `home_page_view_model.dart:122`; `graph_toasts.dart:389`;
  `ignore_dialog.dart:145`. With the cut: `sync_model.dart:48`, `1521`, `push_outcome.dart:56`,
  `projects_window.dart:1248`, `1723`. One shared helper for all.
- Item 2, such a text: jj's text for a config file that is no TOML ends with a line break and has a hint
  (`packages/zanshin_core/test/worker/error_reports_test.dart`, against a real worker).
