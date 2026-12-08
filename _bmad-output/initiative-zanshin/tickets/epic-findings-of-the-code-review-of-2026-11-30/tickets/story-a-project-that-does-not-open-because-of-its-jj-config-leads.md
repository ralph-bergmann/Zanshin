---
id: 62
type: story
title: "A project that does not open because of its jj config leads to the file [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R1]
after: []
refined: true
hitl: false
risk: medium
---

# A project that does not open because of its jj config leads to the file [fix] [UI]

## Description


*(Added 2026-12-08, Ralph — deferred by Story 14.55.)*

**Motivation.** When a jj config file is no longer valid TOML while the project is open, the graph's error card has "Open config file" (Story 14.55). When the file is already invalid before the project opens, such as after a restart of the app, the project does not open. The user then gets "Could not open ‹name›" with jj's text, and no button that leads to the file. `Repo::open` fails with `RepoError::Config`, which carries jj's text and hints but no `ConfigFault`, and `map_repo_err_code` (`crates/zanshin-ffi/src/repo.rs`) sends neither the hints nor a fault. Found by reading the code, not run.

**Scope.**
1. Reproduce it first, with an invalid user file and an invalid repo file. A case that does not reproduce is recorded with its reason and not fixed.
2. The error of a failed open carries the file to repair, as the graph's error does.
3. The message about the failed open has "Open config file" for that file.
4. Once the file is repaired, the project opens without a restart of the app.

**For the refine.** Every place that can show the failed open: the Projects window, File › Open Recent, and the last project at the start of the app. Whether a clone or a new project that fails over the config gets the button too.

**Witnesses.**
- A real-worker test: opening a repository whose config file is not valid TOML gives an error that names the file. Seen failing before the change.
- A widget test: the message has "Open config file", and it opens that file. Seen failing before the change.

**Non-goals.** Opening a project despite an invalid config: the jj CLI refuses it too. The graph's error card (Story 14.55).

**Related:** 14.52, 14.55.


## Requirements

The failed open is reproduced first against a real worker, with an invalid user file and an invalid project file (C1). A
case that does not reproduce is recorded with its reason and not fixed.

1. **The message leads to the file** (R1)
   **Given** a user or project config file that is not valid TOML
   **When** a project does not open because of it
   **Then** the message in the Projects window keeps its title and jj's text, names the file's path, and has the button
   "Open config file"
   **And** this holds for an open from the Projects window, from File › Open Recent, from the project menu's recent
   projects, and for the last project at the start of the app

2. **The button opens the right file** (R1)
   **Given** that message
   **When** the user presses "Open config file"
   **Then** Settings opens on the Config file page of exactly that file, with its text as it is on disk
   **And** for a project file this works while that project is not open, also while another project is open; the page
   then names the project the file belongs to and never shows the other project's file
   **And** for a file Zanshin does not edit (a system or workspace file, for example) the message has no button

3. **After the repair** (R1)
   **Given** the file opened through that message, and no project is open
   **When** the user saves the corrected file in Settings
   **Then** the project opens by itself, and the message goes
   **And** while the project still does not open, the message stays and shows the new reason

4. **After the repair, with another project open** (R1)
   **Given** the file opened through that message, and another project is open
   **When** the user saves the corrected file in Settings
   **Then** the message goes, the other project stays open, and the repaired project opens when the user picks it

5. **Clone, new project and conversion** (R1)
   **Given** a clone, a new project or a conversion that fails because a config file is not valid TOML
   **When** its message shows
   **Then** it has "Open config file" as in criteria 1 and 2
   **And** saving the corrected file does not repeat the clone, the creation or the conversion

## Boundaries

- Must not change: jj's messages and hints, and which errors jj reports. An invalid config still keeps a project from
  opening, as with the jj CLI.
- Not in this story: the graph's error card (Story 14.55), and a config file repaired outside Zanshin: the user then
  opens the project again.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md

## Notes

- Decided (Ralph, 2026-12-08): make a ticket; the message gets the button.
- Decision: 2026-12-08 (Ralph) — "Open config file" shows the file in Settings, also for a project that is not open.
  After the repair the project opens by itself, but only while no other project is open. Criteria 1–5 approved.
