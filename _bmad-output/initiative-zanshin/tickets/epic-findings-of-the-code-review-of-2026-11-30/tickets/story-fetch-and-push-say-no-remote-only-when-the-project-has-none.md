---
id: 65
type: story
title: "Fetch and Push say \"No remote\" only when the project has none, and their tooltips never leave the remote's name empty [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R18]
after: []
refined: true
hitl: false
risk: low
---

# Fetch and Push say "No remote" only when the project has none, and their tooltips never leave the remote's name empty [fix] [UI]

## Description


*(Added 2026-12-08, Ralph — found in the running app after the loop 14.59–14.60.)*

**Motivation.** Two flaws of the Fetch and Push buttons when their list of remotes is empty:
- **A wrong reason.** While a broken jj config keeps the graph from loading, Fetch and Push are disabled with "No remote", although the project has `origin`. jj refuses the reads of the remotes too, and `SyncModel` (`app/lib/src/features/sync/sync_model.dart`) then keeps empty lists. `_disabledReason` (`app/lib/src/features/sync/sync_island.dart`) takes an empty list for a project without a remote. The model already knows that a read failed (`_remotesFailed`), but only Reload uses it. Seen in the running app's semantics tree.
- **An empty name.** The tooltip texts then read "Downloads new commits and bookmarks from ; your own changes stay as they are." and "Choose what to push to ". Seen in the semantics tree, not as a visible tooltip. By the code, a project without a remote gets the same texts.

**Scope.**
1. When the remotes could not be read, Fetch and Push stay disabled, and their reason does not claim that there is no remote.
2. A project without a remote still says "No remote".
3. With an empty list of remotes, no tooltip text of Fetch or Push has a gap where the name belongs. This includes a project that has a remote but no default remote to fetch from or push to.
4. Check the other places that show an empty list of remotes as "none", such as "No remotes" in Settings › Project. The same fault there is fixed too.

**For the refine.** The words of the reason when the remotes could not be read. What the tooltips say without a remote's name.

**Witnesses.**
- A widget test: the reads of the remotes fail, and the reason of Fetch and of Push is not "No remote". Seen failing before the change.
- A widget test: with no remote, the tooltip texts of Fetch and Push have no empty name. Seen failing before the change.
- A widget test: once the reads work again, both buttons are enabled and name the remote.

**Non-goals.** Fetch or Push while jj refuses the config: the jj CLI refuses them too. The graph's error card (Stories 14.55 and 14.63).

**Related:** 14.52, 14.55, 14.62, 14.63.


## Requirements

1. **The remotes could not be read** (R18)
   **Given** an open project whose remotes jj refuses to read, for example because of a broken config
   **When** the user looks at Fetch and Push
   **Then** both are disabled with the reason "The remotes could not be read"
   **And** once jj reads them again, both are enabled and name the remote, without a restart of the app

2. **A project without a remote** (R18)
   **Given** a project without a remote
   **When** the user looks at Fetch and Push
   **Then** both are disabled with the reason "No remote", as today

3. **Remotes, but no default one** (R18)
   **Given** a project that has remotes but no default remote to fetch from
   **When** the user looks at Fetch
   **Then** it is disabled with the reason "No default remote to fetch from"

4. **No gap in the tooltips** (R18)
   **Given** no remote's name to show
   **When** a tooltip of Fetch or Push shows, also to VoiceOver
   **Then** Fetch says "Downloads new commits and bookmarks; your own changes stay as they are."
   **And** Push says "Choose what to push"

5. **Settings** (R18)
   **Given** an open project whose remotes could not be read
   **When** Settings › Project shows
   **Then** no row claims "No remotes" or "No remotes yet. Fetch and push need one."; they say "The remotes could not be
   read"
   **And** other places that show an empty list of remotes as none are checked, and the same fault is fixed there

## Boundaries

- Must not change: when Fetch and Push are enabled, and the reason "Working copy is stale", which wins over these.
- Not in this story: the graph's error card (Stories 14.55 and 14.63).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md

## Notes

- Decided (Ralph, 2026-12-08): make a ticket for this finding.
- Decision: 2026-12-08 (Ralph) — criteria 1–5 approved, with their texts.
