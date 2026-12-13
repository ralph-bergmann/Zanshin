---
id: 104
type: story
title: "The gate notices when the design system's bundle is out of date, its render checks live in the repo, and the unused adherence list goes [DS]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R8]
after: [56]
refined: true
hitl: false
risk: low
---

# The gate notices when the design system's bundle is out of date, its render checks live in the repo, and the unused adherence list goes [DS]

## Description

*(Added 2026-12-13, Ralph — three deferrals of Story 14.56.)*

Nothing in the gate compares the design system's compiled bundle with its sources; 13 hashes went stale that way. The
checks that render the components exist only as scratch files of Story 14.56, so a later edit that drops a prefix or `/n`
passes everything. The adherence list is a third part kept by hand. It was made for Claude Design, nothing reads it, and
it is out of date in many places.

## Requirements

**A. The bundle**

1. **R8 — A changed source:** IF a source's hash in the header of `_ds_bundle.js` does not match the source, THEN a test
   of the gate shall fail.
2. **R8 — A source without a hash, or a hash without a source:** IF a component or UI kit source has no hash in the
   header, or a hash names a file that is gone, THEN that test shall fail.
3. **R8 — It names the file:** WHEN the test fails, its message shall name each file and the `design-artifacts` skill's
   section on the bundle.
4. **R8 — The gate runs it:** WHEN only a file of the design system changed, the gate shall run the test.

**B. The render checks**

5. **R8 — In the repo:** The checks of Story 14.56 and its closing run for the components, the UI kit and the drop menu
   shall live in the `design-artifacts` skill's folder.
6. **R8 — No new tools:** The checks shall run like `bundle_check.js`: on the `design-system-preview` page in the Browser
   pane, without a separate Chrome, Deno or an installed package.
7. **R8 — A clear result:** The checks shall end with one line that says how many passed and failed, and name each failed
   check.
8. **R8 — The skill says so:** The `design-artifacts` skill shall say how to run the checks, that they belong to every
   change of a component, and that a stale bundle fails the gate.

**C. The adherence list**

9. **R8 — The list goes:** `_adherence.oxlintrc.json` shall be gone.
10. **R8 — The reason is written down:** The design system's readme shall say in its Sync section that the list is gone,
    and why.

## Invariants & Boundaries

- Must not change: what the design system's components and the UI kit look like and do; `bundle_check.js` and how the
  bundle is rewritten.
- Non-goals: compiling the bundle in the gate; a JavaScript toolchain in the gate; the render checks in the gate;
  publishing to claude.ai.

## Verification

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 1, 3 | A source changed by one character | The test fails and names the file and the section | Seen failing, then passing |
| 2 | A source without a hash; a hash without a source | The test fails and names it | Seen failing, then passing |
| 4 | A change of a `.jsx` file only | The gate's plan has the step with the test | Test of the gate plan |
| 5, 6, 7 | The checks on the preview page | All pass | Run in the Browser pane |
| 5 | A component loses its prefix, or `/n` | The matching check fails by name | Seen failing, then passing |
| 9 | — | No file and no reader left | Search |

Verify: Change one design-system source without its bundle: the gate fails and names the file. Run the render checks the
way the design-artifacts skill says: they pass.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R8, C1–C2
- skill — .claude/skills/design-artifacts/SKILL.md, section E
- related — 14.56, 14.89, 14.8

## Notes

- Decision: 2026-12-13 — make one ticket from the three deferrals, with the consequence that the gate fails when the
  bundle is out of date (Ralph).
- Decision: 2026-12-13 — the render checks are run by hand, not in the gate (Ralph).
- Decision: 2026-12-13 — the render checks run in the Browser pane like `bundle_check.js`, without Chrome or Deno of
  their own (Claude's proposal after Ralph's question, approved with these criteria).
- Decision: 2026-12-13 — the adherence list goes instead of getting a test, because nothing reads it (Ralph).
- What is there: packages/zanshin_ui/test/design/ds_parity_test.dart opens `_ds_bundle.js` only for icon markup; a hash is
  the first 12 hex digits of the source's sha256. All 77 hashes match, and every `.jsx` file has one (checked 2026-12-13).
- A test that reads a file outside its package needs that path in crates/xtask/src/tasks/gate_plan.rs; the design system's
  folder has a rule there already.
- The scratch files of Story 14.56 and its closing run lay in /private/tmp/claude-502/s/104048767320/scratchpad on
  2026-12-13 (components, kit, film, label and drop .witness.js). They ran in a headless Chrome through ds_run.ts, which is
  not wanted here. kit.witness.js already drags with `PointerEvent`s the page makes itself; drop.witness.js uses the
  browser's own mouse (`mouse`) and needs the same way. If the files are gone, both plans describe what they check.
- Item B changes files of a skill (.claude/skills/design-artifacts/).
- Evidence for C: no file of the repo but plans, tickets and the readme's log names `_adherence.oxlintrc.json`, oxlint is
  not installed, and `build_ds.py` does not publish it. Eight components have props the list refuses (`DiffHunk`,
  `DiffView`, `FileRow`, `Chip`, `ConfirmDialog`, `ScrollArea`, `Tooltip`, `Toast`), and 16 components with props are not
  in it at all (checked 2026-12-13).
- Evidence: Story 14.56's plan, deferred.
