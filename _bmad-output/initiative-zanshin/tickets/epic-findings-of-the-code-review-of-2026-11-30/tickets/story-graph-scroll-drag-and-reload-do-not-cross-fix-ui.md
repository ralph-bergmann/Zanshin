---
id: 4
type: story
title: "Graph — scroll, drag and reload do not cross [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R4]
after: []
refined: true
hitl: false
risk: low
---

# Graph — scroll, drag and reload do not cross [fix] [UI]

## Description

*(Added 2026-11-30, Claude — code review.)*

**Motivation.** Six findings where scroll, drag and reload reactions meet in `_CanvasController` and `GraphViewModel` (report §2.2). G2 can run a verb on the wrong change.

**Scope.**
1. G2: the drop target is resolved again when the canvas scrolls during a drag. Reproduce first: it is read from the code only.
2. G3: a layout request in flight when a drag starts does not land during the drag; the reload runs after it.
3. G1: a far "Go to" jump notifies the minimap and the overlay layers.
4. G4 (decision 14.c, design round of 2026-12-01): a failed watcher shows in the stale notice's slot as a pill of its own: the `--warn` mark, "The graph may be out of date · live updates missed a change", the watcher's message as the sentence's tooltip, and a quiet "Reload" button that runs the existing Reload (⌘R). `degraded` clears on the next watcher event or after a successful Reload. When the working copy is stale too, the stale notice wins the slot; the project capsule's status dot does not change. The failure is simulated, in the DS card (`design-artifacts`) and in a catalogue use case, because the real error will probably never occur.
5. G5: abandon clears the selection only when the selected change was abandoned.
6. G6: the drag ghost's `OverlayEntry` is disposed.
7. P7 (a reviewer's report; reproduce first): an operation event clears the drop preview of the current target too, as Story 10.10 item 4 asks; today the cache is cleared on the next target change (`graph_drag.dart:261-297`).

**Non-goals.** Splitting the two controllers (14.13).

**Witnesses.**
- A test per item; for G3 a load that completes while `drag.holding`. The scripted source holds the layout request across `drag.start`; no drag test does that today (T47).
- G2: `graph_drag_test.dart:1210-1260` scrolls under a resting pointer in its setup and needs the menu on the old target (T38); it changes with the fix.
- G5: the witness abandons a change that is not selected; `graph_view_model_test.dart:715-724` abandons the selected one (T34). Story 10.9's "abandon: nothing is selected" gets a dated note.
- Marionette: a far jump moves the minimap band with the canvas.

**Related:** 14.13.


## Requirements

Each finding is reproduced first (C1); its witness is a widget or view-model test seen failing before
the change (C2). A finding that does not reproduce gets no fix: the plan's `## Auto Run Result` names it
with the reason. Fixtures come from the fixture repository of 14.24, where key, change id and commit id
differ.

1. **A scroll during a drag moves the drop target** (R4, G2)
   **Given** a card dragged and held still over card A
   **When** the canvas scrolls under the pointer until card B is under it, and the pointer is released
   **Then** the drop target is B
   **And** the verb runs on B, not on A
   **And** the drag test that scrolled under a resting pointer (T38) expects B's menu

2. **A layout in flight waits for the drag** (R4, G3)
   **Given** a layout request that started before a drag started and completes while the drag is held
   **When** it completes
   **Then** the canvas keeps the layout it had when the drag started
   **And** the new layout is shown after the drop or the cancel, once

3. **A far "Go to" moves the minimap and the overlays** (R4, G1)
   **Given** a "Go to" to a change far outside the viewport
   **When** the canvas jumps there
   **Then** the minimap band and every overlay layer show the new offset in the same frame, without a further scroll
   **And** a Marionette run shows the minimap band moving with the canvas

4. **A failed watcher shows in the stale notice's slot** (R4, G4, decision 14.c)
   **Given** the watcher reported an error and the working copy is not stale
   **When** the graph is shown
   **Then** the slot shows a pill with the `--warn` mark and "The graph may be out of date · live updates missed a change"
   **And** the sentence's tooltip is the watcher's message
   **And** the pill's quiet "Reload" button runs the existing Reload (⌘R)
   **And** the project capsule's status dot does not change

5. **The pill goes when updates come back** (R4, G4)
   **Given** the pill is shown
   **When** the next watcher event arrives, or a Reload succeeds
   **Then** the pill is gone
   **And** a failed Reload keeps the pill

6. **The stale notice wins the slot** (R4, G4)
   **Given** the watcher failed and the working copy is stale
   **When** the graph is shown
   **Then** the slot shows the stale notice, not the pill

7. **The failure can be seen without a real one** (R4, G4)
   **Given** the design system and the catalogue
   **When** Ralph opens the stale notice's DS card or the catalogue's use case for the pill
   **Then** each shows the pill with a simulated watcher failure

8. **Abandon keeps a selection it did not touch** (R4, G5)
   **Given** change A selected
   **When** change B is abandoned
   **Then** A stays selected
   **And** abandoning the selected change still clears the selection

9. **The drag ghost is disposed** (R4, G6)
   **Given** a drag that ends by a drop or a cancel
   **When** the ghost is removed
   **Then** its `OverlayEntry` is disposed too

10. **An operation clears the current drop preview** (R4, P7)
    **Given** a drop preview shown for the current target
    **When** an operation event arrives while the pointer stays on that target
    **Then** the preview is read again for the new repository state, as Story 10.10 item 4 asks

## Boundaries

- Must not change: what a drop does when nothing scrolls or reloads during the drag.
- Must not change: the stale notice's look and its rules when the watcher works.
- Not in this story: splitting `_CanvasController` and `GraphViewModel` (14.13).
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only; publishing to claude.ai is Ralph's.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §2.2 and §12.6
- design system — _bmad-output/implementation-artifacts/design_system/components/overlays/StaleNotice.jsx
- decision — the epic's Notes, 14.c and the design round of 2026-12-01

## Notes

- Decision: 2026-12-04 — Story 10.9's "abandon: nothing is selected" exists only in tag `v6-final`; criterion 8 is its dated correction, and no archived file is edited (Claude, refine of 14.4).
- 14.7 replaces the watcher's queue with one flag per event kind; an error event still arrives with its latest message, so criterion 4 does not depend on the order of the two stories.
