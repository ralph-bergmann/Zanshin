---
title: 'A commit id looks the same everywhere, and a click on an id in a peek copies it'
type: bugfix
ticket: 119
created: '2026-12-16'
status: built
baseline_revision: '0918190774842c5c3a096210c6a6e726c67161ba'
route: full
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/implementation-artifacts/design_system/components/graph/ChangeId.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/PeekCard.prompt.md
  - .claude/skills/design-artifacts/SKILL.md
warnings: [oversized]
deferred:
  - summary: >-
      In the inspector's header "Copied" can show for up to 1.3 seconds under the id of a change that was not copied.
    evidence: |-
      Read in the code, not seen: the header's two CopyId widgets have constant keys, the inspector does not rebuild
      its header per change, and _CopyIdState does not react when its id changes. Copy an id, select another change
      within 1.3 s: the bubble stays and now stands under the new change's id, while the clipboard holds the old one.
      The header was like this before this story. Ending the bubble when the full id changes would fix it.
    location: >-
      app/lib/src/features/graph/copy_id.dart (_CopyIdState), app/lib/src/features/graph/graph_inspector.dart (_HeaderIds)
    severity: low
    resolved: >-
      2026-12-16 — fixed (plan-14-119-closing-run, commit c9856707): "Copied" ends for good in the frame in which another
      full id takes the place, in the header and in the peeks.
---

<intent-contract>

## Intent

**Traces:** R5, REQ-01, REQ-02, REQ-03, REQ-04, REQ-05, REQ-06, REQ-07, REQ-08, REQ-09, REQ-10, REQ-11, REQ-12, REQ-13, REQ-14, REQ-15, REQ-16

**Problem:** Every change id goes through one shared renderer, but each place cuts and styles a commit id on its own. So the inspector's header shows `f3bef9a5` with a bold prefix and a small `git`, and the peek right below it shows `004c20f1` plain. The ids in a peek cannot be copied with a click.

**Approach:** Give the 8-character commit id a shared renderer that draws it as a change id is drawn. Let the header's copying id serve the peeks too, for all three peeks: beside a graph card, in a stack's list, and the parent's in the inspector. The parent peek then needs no "Copy change id" button. The guard test and the design system follow.

## Boundaries & Constraints

**Always:**

- A commit id of the 8-character form and a change id beside it have the same bold weight (700) and the same colour for the prefix (`--text`). The rest of a commit id is `--text-faint`.
- The peek beside a graph card and the one in a stack's list stay out of VoiceOver and add no Tab stop.
- A peek opens and closes when it does today.
- Work in the simplest way that does the job; keep the app's house rules (`_bmad-output/project-context.md`): SPDX line, at most one public widget per file, `// WHY:` over a StatefulWidget, strings through ARB, no story numbers in comments you write or rewrite.

Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Do not change how a change id looks as `ZsChangeId` draws it, nor the 5 characters on a graph card.
- Do not change a commit id of 12 characters (jj's own sentences, toasts, the Push window), an operation id, or an id in a command shown as text.
- Do not change "Copy change id" in the right-click menu of a parent id and of a card.
- No change to the Rust side, the FFI or `packages/zanshin_core`.
- Do not edit `_bmad-output/project-context.md` (the story loop adds the rule after the gate), a ticket file, or anything on claude.ai.

Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| REQ-01, REQ-03 | Known prefix | Prefix length 3: header, each of the three peeks, a search hit by commit id, the Undo Timeline | 3 characters in weight 700 and `--text`, 5 in `--text-faint` | No error expected |
| REQ-02 | Long prefix | Prefix length 9 | 9 characters, all bold | No error expected |
| REQ-04 | Unknown prefix | Prefix length 0; in the Undo Timeline, the read of the names was refused | 8 characters, none bold | No error expected |
| REQ-07 | Divergent or hidden change | Click its change id in a peek | The clipboard holds the full change id with `/n`; the tooltip names the same text | No error expected |
| REQ-10 | Clipboard refuses | The write throws, in the header and in each peek | The full id as selectable text near the id, inside the window; it stays when the peek closes | An outside click or Esc closes it; after Esc the focus is back where it was |

</intent-contract>

## Code Map

- `packages/zanshin_ui/lib/src/controls/zs_change_id.dart` -- `ZsChangeId` (`short`, `span`, `_shown`, weight 700). Reuse it for the commit id; do not copy its logic. Exported in `packages/zanshin_ui/lib/zanshin_ui.dart`. Tests: `packages/zanshin_ui/test/controls/zs_change_id_test.dart`; helper `boldMarks` in `packages/zanshin_ui/test/helpers/bold_marks.dart`, `paintedMarks` in `app/test/helpers/bold_marks.dart`.
- `app/lib/src/features/graph/graph_inspector.dart`
  - 3400–3666: `_CopyId`, `_CopyIdState`, `_CopyIdText`, `_CopyIdController`, `_CopyIdBelow`, `_CopyIdPopover` (the copying id); 3714–3770: `_commitIdSpan` (weight 600, goes) and `_HeaderIds`.
  - 4660–5329: the parent link and its peek. `_ParentLinkBody` hosts `copyId.failed` and `copy()`; `_ParentLinkMenu` has the right-click menu (stays, through `_copyFromMenu`) and `copyId.link`; `_ParentLinkId` uses `copyId.idFocus`; `_ParentPeekCard` has the two buttons; `_ParentPeekController` has `copied`, `_copiedTimer`, `copy`, `copyId`. With the button gone, only the link's focus node is still needed.
- `app/lib/src/features/graph/graph_peek.dart` -- `GraphPeek` (class doc, `actions` in an `OverflowBar`), `_PeekMeta` (both ids). A layout without commit prefixes shows no commit id in the peek (`commitPrefixLength > 0`); keep that.
- `app/lib/src/features/graph/graph_canvas.dart` 2211 `_PeekLayer` and `app/lib/src/features/graph/graph_stack_popover.dart` 310 `_StackCallout` -- the two pointer-only hosts of `GraphPeek`. Both sit under `ExcludeSemantics` and close when the pointer leaves their `MouseRegion`.
- `app/lib/src/features/graph/graph_search_field.dart` 1742 `_ChangeRowMain`; `graph_search_index.dart` 66, 88, 192 `GraphSearchChange` (has no commit prefix yet; `layout.commitIdPrefixLengthOf(node)` gives it); `graph_search_controller.dart` 519 `_change` (`f.commitPrefixLen`).
- `app/lib/src/features/undo_timeline/operation_changes_model.dart` -- `_shortCommit` 79, `lineOf` 255, `_names` / `_readNames` 565, `OperationChangeLine` 789, `_Line` 1124, `_CommitRow` label 1174. When a commit's summary is unknown the line shows the whole commit id; that stays.
- `app/lib/src/features/graph/graph_change_id.dart` -- where a backend answer becomes a `ZsChangeId`.
- `app/test/change_id_guard_test.dart` -- the guard and its matcher cases. 12-character cuts to keep: `app/lib/src/features/sync/push_sheet.dart` 1709, `app/lib/src/features/graph/graph_toasts.dart` 758.
- `app/lib/l10n/app_en.arb` 639–702 -- `inspectorCopyId`, `inspectorIdCopied`, `inspectorParentCopy`, `inspectorParentSelect` and their descriptions; regenerate with `flutter gen-l10n` in `app/`.
- Catalogue: `app/widgetbook/folders/graph.dart` 1720–1810 (peek use case, with the parent peek), `app/widgetbook/folders/controls.dart` ~2231 (change id matrix), `app/widgetbook/folders/undo_timeline.dart` ~292; smoke test `app/test/widgetbook/catalogue_smoke_test.dart`.
- App tests to extend: `app/test/features/graph/graph_peek_test.dart`, `graph_inspector_test.dart` (661–933 header ids, 1365–1760 parent peek), `graph_view_test.dart` (card peek), `graph_stacks_test.dart` (stack list), `graph_search_field_test.dart`, `graph_search_index_test.dart`, `graph_search_controller_test.dart`, `real_shapes_layout_test.dart` 120; `app/test/features/undo_timeline/operation_changes_model_test.dart`.
- Design system, `_bmad-output/implementation-artifacts/design_system/` (below: DS): `components/graph/ChangeId.{jsx,d.ts,prompt.md}`, `components/overlays/PeekCard.{jsx,d.ts,prompt.md}`, `overlays.css` 29–49, `overlays.card.html`, `components/graph/immutable.card.html`; kit `ui_kits/desktop/inspector.jsx` 133–156 `ZKCopyId` and 286, `graph.jsx` `ZKPeek`, `app.jsx` 518 `onHover` (closes the peek as soon as the pointer leaves the card), `search.jsx` 242, `data.js` ~140–156 (`zkPrefixes`, `zkCid`), `kit.css` 116–124; `_ds_bundle.js`, `_ds_manifest.json`, `readme.md` (Sync section). Checks: `.claude/skills/design-artifacts/SKILL.md` section E, `render_check.js`, `bundle_check.js`, `packages/zanshin_ui/test/design/ds_bundle_test.dart`.

## Tasks & Acceptance

**Execution:**

- [x] `packages/zanshin_ui/lib/src/controls/zs_commit_id.dart`, `packages/zanshin_ui/lib/zanshin_ui.dart` -- add and export `ZsCommitId(id, {prefix = 0})` with `short()` and `span(style, {strong})`, both through `ZsChangeId` -- one renderer, so the two ids cannot drift apart.
- [x] `packages/zanshin_ui/test/controls/zs_commit_id_test.dart` -- prefix 3, 9, 0, and an id shorter than 8.
- [x] `app/lib/src/features/graph/copy_id.dart` -- move the copying id out of the inspector as the public widget `CopyId`, with one constructor for a change id (`jj`) and one for a commit id (`git`); the refusal popover outlives the id (Design Notes).
- [x] `app/lib/src/features/graph/graph_inspector.dart` -- use `CopyId` in the header; drop `_commitIdSpan`; take the Copy button, its "Copied" state and the refusal popover out of the parent link and its controller; correct the comments that name the button.
- [x] `app/lib/src/features/graph/graph_peek.dart` -- both ids as `CopyId`; one optional `action` at the right end instead of `actions`; class doc.
- [x] `app/lib/src/features/graph/graph_canvas.dart`, `app/lib/src/features/graph/graph_stack_popover.dart` -- `ExcludeFocus` around the two pointer-only peeks.
- [x] `app/lib/src/features/graph/graph_search_index.dart`, `graph_search_controller.dart`, `graph_search_field.dart` -- carry the commit prefix length and draw the hash with `ZsCommitId`.
- [x] `app/lib/src/features/undo_timeline/operation_changes_model.dart` -- give a line its commit id beside its change id, drawn with `ZsCommitId`; the spoken label keeps its text.
- [x] `app/test/change_id_guard_test.dart` -- a cut of a commit id passes only at 12 characters; update the doc comment, the matcher cases and the failure text.
- [x] `app/lib/l10n/app_en.arb` and the generated files -- the descriptions say where each string is used now.
- [x] `app/widgetbook/**`, `app/test/**` -- the catalogue's peeks and timeline follow; tests for every matrix row and criterion below, red first.
- [x] DS files of the Code Map -- a shared `CopyId` component takes over the kit's `ZKCopyId`, `PeekCard` draws both ids with it (new prop for the commit prefix), the parent peek has only "Select parent", the kit's search bolds the commit id's prefix, the kit's peek lets the pointer move into it; prompts, cards, bundle, manifest, dated Sync line in `readme.md`, render checks.

**Acceptance Criteria:**

- REQ-01: WHEN the header, a peek, a search hit by commit id or the Undo Timeline shows an 8-character commit id, the app shall show its unique prefix bold and the rest faint.
- REQ-05: WHEN one of the three peeks is open, the app shall show `jj` lowered after its change id and `git` lowered after its commit id.
- REQ-06: WHEN the user clicks an id in one of the three peeks, the app shall put the full id into the clipboard.
- REQ-08: WHEN an id in a peek was copied, the app shall show "Copied" under it and announce "Copied".
- REQ-09: WHILE the pointer rests on an id in a peek, the app shall show "Click to copy" with the full id.
- REQ-11: The parent peek shall show no "Copy change id" button.
- REQ-12: The parent peek shall show "Select parent" at the right end of its last row.
- REQ-13: WHEN the parent peek is open and the parent link has the focus, Tab shall reach its change id, its commit id and "Select parent", in this order.
- REQ-14: WHEN an id in the parent peek has the focus, ↩ and Space shall copy it, and the peek shall stay open.
- REQ-15: IF Dart code in `app/lib` or `packages/zanshin_ui/lib` cuts a commit id to 8 characters, with or without a `change-id-ignore` marker, THEN the guard test shall fail and name the file and the line.
- REQ-16: WHEN the DS cards and the UI kit are rendered in Night and Paper, they shall show the ids as the app does, with no console error, `differing 0, stale hashes 0` and no failed render check.

## Implementation Notes

- `ZsCommitId` draws through `ZsChangeId`. `CopyId.change` and `CopyId.commit` take the id objects, a semantics identifier and a font size (11.5, the header 12). The identifiers in a peek are `peek-change-id` and `peek-commit-id`; the refusal popover's is the id's with `-popover`.
- The guard test sorts each cut in two steps: whose id it is (the marker's reason or the receiver's name), then whether its length passes.
- `app/test/helpers/peek_ids.dart` holds the checks that all three peeks share; `hugeStackLayout` in `graph_harness.dart` takes commit ids and commit prefixes.
- The catalogue's timeline page needed no change: its sample names already carry a commit prefix.
- The design system's manifest now names `CopyId`, so `app/test/widgetbook/ds_manifest_parity_test.dart` maps it to the peek page (`graph/peek/open`).
- DS `PeekCard`: the ids are Tab stops only with an `action`, that is in the parent peek. `commitPrefix` defaults to 0 (unknown, nothing bold), as `ZsCommitId` does.
- Known difference: in the UI kit the refusal popover is a child of the id and goes with the peek; in the app it stays. `CopyId.prompt.md` says so.
- A rest parameter (`...hov`) in a kit component breaks: Babel puts its list of names into one global that the next kit file overwrites. `ZKPeek` takes one `hov` object instead.
- `render_check.js` has 34 new checks (307 instead of 273, four of them from the review): `PeekCard`, `CopyId`, the pointer's way into the kit's peek, the copy there, and the commit id's prefix in the peek, the inspector and the search.

## Plan Change Log

## Review Triage Log

### 2026-12-16 — Review pass

- verdicts: 45 findings — high 0, medium 0, low 35, false 10, maybe-false 0
- The implementing subagent could not be continued in this run (a resumed agent runs in the background), so the patches were applied in the session.
- findings (blind-hunter):
  - `[low]` `[patch]` In a search row and in the Undo Timeline the two ids differ, while the documents say they look the same — in a search row the commit id had 11.5 px beside the change id's 12; it has 12 now, as in the design system. The rest of a change id stays muted in both places (the ticket keeps its look), so the comment of `ZsCommitId` and `ChangeId.prompt.md` no longer claim one look.
  - `[low]` `[patch]` `CopyId.jsx`: a second click loses its "Copied" early — the first copy's timer cleared it; the timer is restarted now, with a render check.
  - `[false]` `[reject]` `CopyId.jsx` has no failure path without the Clipboard API — `navigator.clipboard` is missing only in an insecure context; the pages run on localhost and on claude.ai over https.
  - `[false]` `[reject]` `CopyId.jsx` claims a prefix of 2 when none is given — that is `ChangeId`'s documented default, and `CopyId.d.ts` says so ("default 2; 0 when it is unknown"); every caller passes a prefix.
  - `[low]` `[patch]` `CopyId.prompt.md` describes behaviour that the component lacks — the popover above the id is the app's alone; the sentence says so now. The VoiceOver line describes the app, as in every other prompt of the design system.
  - `[low]` `[patch]` No test for a clipboard that answers after the peek has closed — added two, see Witnesses.
  - `[low]` `[reject]` In the header nothing but the user closes the refusal popover — REQ-10 says "until an outside click or Esc". It takes a clipboard that refuses and a menu shortcut while the popover has the focus; the fix needs a second mode of `CopyId`.
  - `[low]` `[defer]` "Copied" can show under an id that was not copied — real in the inspector's header when another change is selected within 1.3 s; the code was like this before.
  - `[low]` `[reject]` The guard accepts `math.max(prefix, 12)` and `math.min(limit, 12)` — neither is the 8-character form REQ-15 is about; a stricter check needs a parser.
  - `[low]` `[patch]` The guard has a false positive and a gap it does not mention — a reason that says "hash" counts as a commit id now, and both limits stand in the test's comment.
  - `[low]` `[reject]` The semantics identifiers are the same in two parent peeks open at once — only on a merge, with the focus in one peek and the pointer on the other link; unique ones need a parameter through `GraphPeek`.
  - `[low]` `[patch]` `@inspectorIdCopied` says "in the inspector" — corrected, localizations generated.
  - `[low]` `[reject]` The catalogue shows no "Copied" state — the removed sample showed the button that is gone; a click on an id in the catalogue's peek shows the state.
  - `[low]` `[reject]` Test helpers beside the ones they repeat — the older local helpers of `graph_inspector_test.dart` work; replacing them touches tests this story has no part in.
  - `[false]` `[reject]` `GraphSearchChange.commitPrefixLength` defaults to 0 — both places that read a commit pass it, and 0 means "unknown", as in `ZsCommitId`; nothing forgets it.
  - `[false]` `[reject]` The diff lacks `_ds_manifest.json` — it was left out of the review's diff because it is one line of 125 kB; the tree has it, and its only change is the entry for `CopyId`.
- findings (edge-case-hunter):
  - `[low]` `[reject]` The refusal popover stays over a dialog or another change — as the header's popover above.
  - `[low]` `[reject]` A copy refused to the keyboard, with the pointer not on the peek: the peek closes and Esc lands on the parent link — the plan's rule for the peek; the link is also where the focus went before this story.
  - `[low]` `[reject]` A click on Copy in the popover's context menu closes the popover — the code did so before; ⌘C works, and the clipboard has just refused.
  - `[low]` `[reject]` "Copied" is cut off under the root's peek at the window's bottom — only there, and the copy is announced; nobody needs the root's id of z's.
  - `[low]` `[patch]` `CopyId.jsx`: both failure popovers stay open when one id is clicked after the other — a press on another id counts as outside now, with a render check.
  - `[low]` `[patch]` `CopyId.jsx`: the first copy's timer clears the second "Copied" — as above.
  - `[low]` `[patch]` The kit's peek comes back after a scroll closed it — entering an open peek starts no timer any more, with a render check.
  - `[low]` `[reject]` The popover does not follow its id when the window is resized — the resize must come between a refused copy and Esc.
  - `[low]` `[patch]` The guard passes `id.substring(0, 8); // change-id-ignore: a hash` — as the guard's gap above.
  - `[false]` `[reject]` The Undo Timeline's spoken label is longer when the prefix is longer than 8 — REQ-02 makes the shown id longer, and VoiceOver reads an id as it shows.
  - `[low]` `[patch]` `@inspectorIdCopied` — as above.
- findings (verification-gap):
  - `[low]` `[patch]` A clipboard answer after the peek has closed is untested — as above.
  - `[low]` `[patch]` No test sees that `jj` and `git` are lowered and small — `paintedLooks` gives the size too, and the peek test compares the word's place with the id's.
- findings (intent-alignment):
  - `[low]` `[patch]` jj's refusal hint in a toast has a plain commit id of 8 characters — it is jj's sentence, which the app shows as jj wrote it, and the change id beside it is plain too. The documents claimed 12 characters for every sentence of jj; corrected in `readme.md`, `ChangeId.prompt.md` and the comment of `ZsCommitId`.
  - `[false]` `[reject]` The app's peek shows no commit id with an unknown prefix, the design system 8 plain characters — nothing is bold in either, as REQ-04 asks; jj's layouts always have the prefix, only a constructed one has none.
  - `[low]` `[patch]` The guard's scope — as the guard's gap above. Test code and the bridge show no ids; a search of every package's `lib` found no other cut to 8.
  - `[low]` `[reject]` The kit has one of the three peeks — it was so before; the parent peek stands in the card *Overlays* and in the render checks.
  - `[low]` `[patch]` Size and rest colour in a search row and in the Undo Timeline — as above.
  - `[false]` `[reject]` The change id in a peek changed its colour — the ticket asks for it: "the ids in a peek look … as in the inspector's header".
  - `[low]` `[reject]` The header's refusal popover is an overlay of its own — as above; the matrix asks that the focus goes back to where it was.
  - `[false]` `[reject]` A refused copy no longer closes the parent peek — the peek keeps its own rule, which the ticket asks for; before, the button closed it.
  - `[false]` `[reject]` The kit's peek stays while the pointer is on it — the app's does, and its ids cannot be clicked otherwise.
  - `[low]` `[patch]` No test that `jj` and `git` are lowered — as above.
  - `[low]` `[reject]` No test of a hidden commit in a peek, nor of `/n` in the stack's — `ZsChangeId.full` gives both, and the header's test has a hidden commit.
  - `[low]` `[reject]` No test of an outside click in a live peek — it is tested on a `GraphPeek` alone and in the header; the popover is the same.
  - `[low]` `[reject]` No test of the two other pairs of key and id, nor of Tab when the pointer opened the peek — the control core handles both keys for every control.
  - `[low]` `[reject]` `render_check.js` does not switch the theme — both themes were looked at by hand, see the verification notes.
  - `[false]` `[reject]` The diff lacks `_ds_manifest.json` — as above.
  - `[low]` `[patch]` `@inspectorIdCopied` — as above.

## Design Notes

- **The refusal popover outlives the peek.** A peek beside a card closes when the pointer leaves it, so a popover that hangs on the id (an `OverlayPortal`, as today) would go as soon as the pointer moves onto it to select the text. `CopyId` therefore inserts an `OverlayEntry` into `Overlay.of(context)`, which removes itself on an outside click or Esc. It holds its own `FocusNode` and takes the focus after its first frame. Read the id's rect, the overlay and `InheritedTheme.capture` before the clipboard answers: the id may be gone by then. Place it with Flutter's `positionDependentBox` (left edges aligned, 8 below the id, above it when there is no room), so that the whole id is inside the window. Removing the focused node gives the focus back to what had it before (`FocusAttachment.detach`), so no host has to say where it goes.
- "Copied" stays an `OverlayPortal` at the id: it may go with the peek, and it is announced.
- **The parent peek needs no copy state of its own.** Its controller keeps one `FocusNode` for the link. A refused copy no longer closes the peek by itself; the peek closes by its own rule once pointer and focus have left it.
- **Tab order:** the link keeps order 0 in its `OrderedTraversalPolicy`; nodes without an order follow in reading order, which is change id, commit id, "Select parent".
- **Colour of the peek's change id:** its rest changes from `--text-dim` to `--text-faint`. The design system's `PeekCard` and the inspector's header have it faint, and the ticket wants the parent peek's two ids to look like the header's two (Ralph, 2026-12-16). The size stays 11.5.
- **Undo Timeline:** the rest of the commit id turns from `--text-muted` to `--text-faint` (REQ-01); the change id there stays as it is, as in a search row.
- **Guard:** a cut counts as a commit id's when the marker's reason names a commit id or the receiver's name contains `commit`. Such a cut passes only with a marker and the length 12.
- **DS:** `CopyId` becomes a component because `PeekCard` cannot use a part of the kit. `ChangeId` also draws a commit id (`length={8}`, its prefix, no offset), so there is no second drawing component.

## Verification

**Commands:**

- `cd packages/zanshin_ui && flutter test` -- expected: all pass, `ds_bundle_test.dart` and `ds_parity_test.dart` included
- `cargo make test-app test/change_id_guard_test.dart`, then the same for `test/features/graph`, `test/features/undo_timeline` and `test/widgetbook` -- expected: all pass
- `cargo make --allow-private test-ui-analyze` and `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` in `app` and `packages/zanshin_ui` -- expected: no change
- The bundle check and the render checks of `.claude/skills/design-artifacts/SKILL.md` section E -- expected: `differing 0, stale hashes 0` and `0 failed`

**Manual checks (if no CLI):**

- The catalogue's peek page in Night and Paper: the parent peek's two ids look like the header's two ids, and "Select parent" sits at the right.
- The changed DS cards and the UI kit in Night and Paper: the same, and no console error.

### Verification notes (2026-12-16)

The full gate did not run (gate rule of this run).

| Check | Outcome |
|---|---|
| `cargo make test-app` with `test/change_id_guard_test.dart`, `test/features/graph`, `test/features/undo_timeline`, `test/widgetbook`, `test/l10n`, `test/architecture` in one run | 2791 passed, 1 failed: `ds_manifest_parity_test.dart` did not know `CopyId`. Fixed |
| `cargo make test-app test/widgetbook test/change_id_guard_test.dart` after that fix | 691 passed |
| `cd packages/zanshin_ui && flutter test` (with `ds_bundle_test.dart`, `ds_parity_test.dart`) | 685 passed |
| `cargo make --allow-private test-dart-analyze`, `test-ui-analyze` | 0 findings each |
| `dart format --set-exit-if-changed` in `app` and `packages/zanshin_ui` | 0 changed |
| `bundle_check.js` | `blocks 78, differing 0, stale hashes 0` |
| `render_check.js` | `render checks: 303 passed, 0 failed` |
| Catalogue, peek page, Night and Paper | Both ids of every peek have the bold prefix and `jj` / `git`; "Select parent" sits at the right; no error in the log. Change id page in Night: the three new commit id rows look like the change id rows |
| DS cards *Overlays* and *Immutable changes*, UI kit, Night and Paper | Both ids look alike in the peeks, in the header and in a search hit by commit id. In the kit a real pointer moved from the card into the peek and a click copied the commit id. No console error |

After the review's patches, all on the patched tree:

| Check | Outcome |
|---|---|
| `cargo make test-app test/change_id_guard_test.dart test/features/graph test/features/undo_timeline` | 2099 passed |
| `cargo make test-app test/widgetbook test/l10n test/architecture` | 695 passed |
| `cd packages/zanshin_ui && flutter test` | 685 passed |
| `cargo make --allow-private test-dart-analyze`, `test-ui-analyze` | 0 findings each, after one finding in a test helper was fixed (a typedef) |
| `dart format --set-exit-if-changed` in `app` and `packages/zanshin_ui` | 0 changed |
| `bundle_check.js` | `blocks 78, differing 0, stale hashes 0` |
| `render_check.js` | `render checks: 307 passed, 0 failed` |
| DS card *Overlays*, Night | Both peeks show `jj` and `git`; the parent peek has "Select parent" alone, at the right |

Two runs of `render_check.js` before the last one failed, with 14 and with 6 checks, each time other ones, among them controls this story does not touch. Both ran in a browser tab that had run the checks before; in the second one a timer of 50 ms took 130 ms. In a new tab it took 52 ms, and all checks passed with the same files.

Not seen: the catalogue's inspector page shows the header's commit id without a bold prefix, because its sample data has no commit prefix. The header's bold prefix is covered by the widget tests (prefix 3 and 9) and was seen in the UI kit. VoiceOver and a real click in the running app were not tried.

**Witnesses** (each failed without the change)

| Test | Failure |
|---|---|
| `zs_commit_id_test.dart` | did not compile: no `ZsCommitId` |
| `change_id_guard_test.dart`: the matcher flags a cut of a commit id to another length than 12, marker or not | `Expected: an object with length of <1>  Actual: []` for `commitId.substring(0, 8); // change-id-ignore: a commit id` |
| `change_id_guard_test.dart`: the scan, with the new matcher and the old code | named `graph_inspector.dart:3723`, `graph_peek.dart:396`, `graph_search_field.dart:1768`, `operation_changes_model.dart:80` |
| `graph_search_field_test.dart`: a hit by commit id sets the unique prefix of 3 / of 9 of the commit id off, in the view and beyond it | `has no match for '*012*34567'`; `has no match for '*012345678*'` |
| `operation_changes_model_test.dart`: a row and a ref line show the bold prefix and the /n of the shown operation, … | `Expected: ['+ *xs*ytzwlp *aaa*aaaaa New', …]  Actual: ['+ *xs*ytzwlp aaaaaaaa New', …]` |
| `graph_inspector_test.dart`: the header sets the unique prefix of 3 (and 9) of the commit id off, at max(prefix, 8) | `Expected: (cmm, FontWeight.w700, …)  Actual: (cmm, FontWeight.w600, …)` |
| … resting 450 ms opens the peek: … Select parent at the right end and no Copy change id … | expected no match, found 1 widget with text "Copy change id" |
| … Tab onto the link opens the peek …; Tab reaches the change id, the commit id and Select parent; ↩ and Space copy an id and the peek stays; Esc closes it | `Expected: ['peek-change-id']  Actual: ['inspector-parent-0-copy']` |
| … in the peek a click on an id copies it whole; … | `Bad state: No element` |
| … a refused copy in the peek: the popover with the whole id outlives the peek until Esc | found 0 widgets (`peek-commit-id`) |
| … a copy refused to the keyboard: Esc in the popover gives the focus back to the id in the open peek | `Expected: ['peek-change-id']  Actual: ['inspector-parent-0-copy']` |
| … a divergent parent links its card …, and copies it whole | found 0 widgets |
| `graph_view_test.dart`: a click on an id copies it whole, /n included; the ids are no Tab stops and not read out | found 0 widgets (`peek-change-id`). With `CopyId` but without `ExcludeFocus`: `Actual: ['peek-change-id', 'peek-commit-id', null, …]` |
| … a refused copy: the popover … outlives the peek until Esc | found 0 widgets |
| `graph_stacks_test.dart`: in a member's peek a click on an id copies it whole; the ids are no Tab stops and not read out | without `ExcludeFocus`: the same list of Tab stops. With the copy taken out: failed in `checkPeekIds` |
| … a refused copy in a member's peek: the popover with the whole id outlives the peek until Esc | with the copy taken out for one run: `Expected: exactly one matching candidate  Actual: Found 0 widgets` in `checkRefusedPeekCopy` |
| `graph_peek_test.dart`: the description body below the subject, the commit id in the meta row after the change id | found 0 widgets |
| … a unique prefix of 3 / 9 / 0: both ids bold … | expected one match, found 0 |
| … a refused copy's popover stays inside the window near its edges; a click outside closes it | found 0 widgets |
| … descLines cuts the body; …; an action at the right end replaces the hint | `Expected: within <1> of <556.0>  Actual: <323.0>` |
| `real_shapes_layout_test.dart`: the peek shows the commit id: the recording carries jj's commit prefix | `Bad state: No element` |
| `render_check.js` on the design system of the baseline revision | `259 passed, 17 failed`, among them `Peek: both ids: got ["*tnr*kslqw*/1*"], want ["*tnr*kslqw*/1*","*f3b*ef9a5"]`, `Peek: jj and git: got [], want ["jj","git"]`, `search: by commit id, its unique prefix: got ["*tn*rkslqw*/1*","*708192*a3"], want ["*tn*rkslqw*/1*","*70*8192a3"]` |
| Review: `graph_search_field_test.dart`, a hit by commit id …, now with the size | `did not find a value matching …:<(012, FontWeight.w700, …` (the commit id had 11.5 instead of 12) |
| Review: `graph_view_test.dart`, the clipboard takes / refuses an id after the peek has closed | with the early return after disposal that the old code had: `Expected: ['Copied']  Actual: []`; `Expected: ['Couldn\'t copy. Select the id to copy it.']  Actual: []` |
| Review: `graph_peek_test.dart`, a unique prefix of 3 / 9 / 0 …, now with the size and the lowered word | without the lowering: `Expected: a value greater than <310.0>  Actual: <309.32…>  jj is lowered` |
| Review: `change_id_guard_test.dart`, a reason that says "hash" | `Expected: [2]  Actual: []` |
| Review: `render_check.js` before the patches | `303 passed, 4 failed`: `Copied shows its whole time after a second copy: got undefined`; `a press on the id beside it too: got ["tnrkslqw","f3bef9a5c0d1"]`; `a scroll closes it for good: got true`, in both peeks |

## Auto Run Result

Status: built

**What changed.** A commit id of 8 characters has one renderer, `ZsCommitId`, which draws through `ZsChangeId`: unique prefix in weight 700 and `--text`, the rest in `--text-faint`, at least 8 characters, nothing bold when the prefix is unknown. The inspector's header, all three peeks, a search hit by commit id and the Undo Timeline use it. The header's copying id became the shared widget `CopyId`; both ids of every peek are one, so a click copies the whole id, `/n` included. The parent peek has "Select parent" alone, at the right, and Tab reaches its two ids before it. The guard test names a hand-made 8-character cut of a commit id. The design system follows.

**Files.**

- `packages/zanshin_ui/lib/src/controls/zs_commit_id.dart` (new), `lib/zanshin_ui.dart` — the renderer and its export
- `app/lib/src/features/graph/copy_id.dart` (new) — the id that copies itself, with "Copied" and the popover of a refused copy
- `app/lib/src/features/graph/graph_inspector.dart` — the header uses `CopyId`; the parent peek lost its Copy button
- `app/lib/src/features/graph/graph_peek.dart` — both ids are `CopyId`; one `action` at the right end
- `app/lib/src/features/graph/graph_canvas.dart`, `graph_stack_popover.dart` — the ids of the two pointer-only peeks are no Tab stops
- `app/lib/src/features/graph/graph_search_index.dart`, `graph_search_controller.dart`, `graph_search_field.dart`, `graph_change_id.dart` — a search hit carries and shows the commit id's prefix
- `app/lib/src/features/undo_timeline/operation_changes_model.dart` — a line has its commit id beside its change id
- `app/lib/l10n/app_en.arb` and the generated file — descriptions only
- `app/widgetbook/folders/controls.dart`, `graph.dart` — the catalogue's commit ids and peeks
- `app/test/**`, `packages/zanshin_ui/test/controls/zs_commit_id_test.dart` — tests, the guard and shared helpers (`helpers/peek_ids.dart`, `helpers/bold_marks.dart`)
- `_bmad-output/implementation-artifacts/design_system/**` — new component `CopyId`, `PeekCard`, `ChangeId`, the two cards, the UI kit, bundle, manifest and `readme.md`
- `.claude/skills/design-artifacts/render_check.js`, `SKILL.md` — the new checks and their number

**Review.** 45 findings from four reviewers: 35 low, 10 false, none medium or high. Patched: 18 findings in ten entries, all low. Deferred: one, low. Rejected: 26 findings, each with its reason in the Review Triage Log.

**Follow-up review:** false. Patched by verdict: high 0, medium 0, low 10.

**Checks.** All targeted checks pass on the final tree, see the verification notes. The full gate did not run, by the gate rule of this run.

**Residual risks.**

- The running app was not tried: no real click, no real clipboard, no VoiceOver.
- jj's refusal in a toast still names a commit by 8 plain characters, because the app shows jj's sentences as jj wrote them.
- `render_check.js` can fail in a browser tab that already ran it; use a new tab.
- Nothing was published to claude.ai.
