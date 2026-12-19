---
name: design-artifacts
description: Use when the Zanshin design system or the app design changes, after every commit that changes `design_system/`, or when Ralph asks to update, publish or back them up — e.g. "DS aktualisieren", "Design-System veröffentlichen", "übernimm das aus dem Design ins DS", "Design sichern". Covers the repo-kept design system, its Design System artifact on claude.ai and the Design canvases that use it.
---

# Design system and designs after Claude Design

Standalone Claude Design (claude.ai/design) was to close on 2026-12-14. Since 2026-10-29 the work lives here:

| What | Source of truth | Published as |
|---|---|---|
| Design system: tokens, components, guidelines, brand book, UI kit | `_bmad-output/implementation-artifacts/design_system/` (this repo; Claude Code edits it in place — there are no more re-downloads) | Design System artifact https://claude.ai/artifact/J5iSiy8cS6Q1EXa44g945d — read-only page (`"editing": "code"`), namespace `ZanshinDesignSystem_a33847` |
| App design: the clickable prototype (the floating client) | `_bmad-output/implementation-artifacts/design/` — `JJ Desktop Client Floating.html` and its `.jsx`/`.css`; Claude Code edits it in place, exactly as Claude Design did (F) | the Browser pane via `.claude/launch.json` → `design-preview` |
| App design: static screen overview (16 boards a–k, state of 2026-10-26) | Design canvas https://claude.ai/artifact/6sAzL5mDcVpWXevbTcempu | itself — a picture, not maintained alongside the prototype; rebuild it when Ralph asks |

Flutter reads `design_system/` directly (`packages/zanshin_ui/test/design/css_token_reader.dart`, `crates/xtask/src/tasks/gate_plan.rs`, specs), so its layout stays as it is: `tokens/*.css`, `components/<group>/<Comp>.jsx|.d.ts|.prompt.md`, `_ds_bundle.js`, `readme.md` (brand book, "Synced through #N").

Canvases with the DS installed (keep this list current): `6sAzL5mDcVpWXevbTcempu` (Zanshin app design).

## A. Publish the DS

Publish after every commit that changes `design_system/`, in a session with Ralph and at the end of a story loop (Ralph, 2026-12-18). Ralph need not be asked while the DS and the canvases are private: `get_artifact` must say `"read": "owner"` for each of them. If one is shared, ask him first; a loop then publishes nothing and says so in its report.

The tools below belong to the `claude-artifacts` server. They take the slug: `8a53df6d-e0a9-43e9-9af7-9f985a103d48` is the DS, `2f7f0992-5843-4188-961a-4c430f7f0e42` the canvas in the list above.

1. The bundle must match its sources: the check in section E ends with `differing 0, stale hashes 0`.
2. `read_file` with `paths: ["project/design-system.json"]` saves the DS's index and names the `version` it belongs to.
3. Find out what to send:

   ```bash
   python3 -I .claude/skills/design-artifacts/prepare_publish.py <saved index> <new folder in the scratchpad> "<what changed, one line>"
   ```

   The script builds the commit that was published last, which the index names, and HEAD, and prints only what differs. `nothing to publish` → done; check only that the canvas names the DS's version (B). If it stops, do what it says.
4. It stops for a new, redrawn or removed logo or icon. Copy the saved index and work in the copy: the script compares the two. `upload_asset` a new or redrawn file and write its record `{name, blob, size, type}` to `assetGroups.<Logos|Icons>.files` (`blob` is the id in the returned url, after `/_blob/`); a new name also goes to `order`, and a removed one leaves both places. Then run the script again with the copy as a fourth argument.
5. One `publish_files` with the printed `FILES`, the printed `REMOVE` as `remove`, and the version of step 2 as `base_version`. A refusal means that someone else has published since: go back to step 2, once. A second refusal goes to Ralph, or into the loop's report.
6. Then B for every canvas in the list above.

## B. Update the DS on a canvas

A canvas holds copies of the DS's `tokens.json`, `components/bundle.js`, `components/bundle.css` and `fonts/` under `project/ds/zanshin/`. Its artboards load the two bundles (bundle.css carries every token; no tokens.css is published).

1. `read_file` the canvas's `project/canvas.json`. Its `designSystems` record names the DS version the copies come from.
2. `copy_file` what the script printed under `CANVAS`, from the DS to the canvas; nothing printed, nothing to copy. If the record names an older version than the one you replaced in A, an earlier update failed: copy all nine files.
3. `edit_version` on `project/canvas.json`: `version` becomes the version that `get_artifact` names for the DS now, `copiedAt` the time now. Change nothing else. Do not take the version from the answer of `publish_files`: seconds later the server makes a newer one itself, to update the artifact's type (seen on 2026-12-18).

## C. Something new in the design belongs in the DS

Make the change in `design_system/` (CSS tokens, the component's `.jsx` + `.d.ts` + `.prompt.md`, `readme.md`), add a dated line to the readme's Sync section saying what came from the prototype or the canvas, then A and B. The rule of the system still holds: the DS leads, designs use its components.

## D. Back up a canvas into the repo (replaces the ZIP download)

`list_files` of the canvas, `read_file` every `project/…` path (`paths`, up to 32 per call) and copy the saved files to `_bmad-output/implementation-artifacts/design-canvas/<canvas name>/` (keep the paths below `project/`; skip `project/ds/`, it is a copy of the DS). Uploaded images (`/_blob/<id>`): `read_asset` with the id. Commit only when Ralph asks.

## E. Changing a component's code

`_ds_bundle.js` is the compiled bundle (format 4, header JSON on line 1, then one `// components/<group>/<Comp>.jsx` + `try { (() => { … })(); } catch …` block per source file, JSX already turned into `React.createElement`, exports assigned to the namespace). No build tool is installed: after editing a `.jsx`, rewrite that file's block in `_ds_bundle.js` by hand to match (look at a neighbouring block for the pattern) and add a new component's name to the header's `components` list. Never leave a literal `</script` or `<!--` in it (the script refuses).

Check the bundle against its sources after every block you rewrite, and before an A: `preview_start` `design-system-preview`, open `http://localhost:8767/`, and run the text of `bundle_check.js` (this folder) in `javascript_tool`. It recompiles every source with the Babel version the prototype loads and prints each block as `identical`, `equivalent` (whitespace or escapes only) or `DIFFERS`, and each header `sourceHashes` entry that no longer matches its source as `STALE HASH`; the last line must read `differing 0, stale hashes 0`. To let it rewrite the differing blocks and stale hashes instead of doing it by hand: set `window.DS_FIX = true` and run the check (it returns at once and keeps posting the new bundle from a page timer), then run `bundle_receive.ts` in the foreground (its header has the command; it exits after the write), then rerun the check without `DS_FIX` to see the zeros.

A stale bundle fails the gate: `packages/zanshin_ui/test/design/ds_bundle_test.dart` compares the header's `sourceHashes` with every script below `components/` and `ui_kits/`, and with the blocks, and names each file that changed, has no hash or no block, or is gone. It does not compare a block's code; `bundle_check.js` does. `DS_FIX` only updates what is there, so a new or a removed source is yours to do by hand: a new one gets its block and a `sourceHashes` entry (the first 12 hex digits of its sha256, `shasum -a 256 <file>`), a removed one loses both, and a component also its name in `components`.

Every change of a component or of the kit also gets the render checks, once the bundle is in step (they take the components from `_ds_bundle.js`): on the same page, with the pane in view (if it is hidden, see below), run the text of `render_check.js` (this folder) in `javascript_tool`. It checks `Menu`, `PeekCard`, `CopyId`, `PushDialog`, `ChangeCard`'s spoken label and the lists of `Select`, `MenuButton` and `SplitButton` in a `ConfirmDialog` and in a `Dialog` on their own, what ⌃↩ passes, the menu keys of `ProjectRow` and the keys of `FileRow`, and in the kit the change ids with their prefix and `/n`, the commit ids with theirs, the copy in the peek and in the inspector, the operations, the keys of the inspector's file list, the row menu of the Projects window, the one size of the Settings window on every tab and page, its Config file page in the least window after a refused Save, the drop menu and the pointer's way to it. What it does not cover, it says nothing about: a change of something else that can break gets a check of its own there. The checks take three to five minutes, longer than one call may: while the answer is `still running`, run `await DS_RENDER()` again. The last line must read `render checks: N passed, 0 failed`; each `FAIL` line above it names a failed check with what it got and what it wanted. N was 537 on 2026-12-19; a smaller one means that checks did not run. Where a change is meant to show something else, change its check in `render_check.js` with it. The gate does not run these checks.

The checks need a page that draws frames. The Browser pane draws them only while it is in view: hidden, it draws none for long stretches, and checks fail at random, other ones in each run. So paste the script only while `tabs_context` does not call the pane hidden, and keep the pane in view until the report is there. Otherwise, as in an unattended run, start `design-system-preview` and run the same checks in headless Chromium (the headless shell that Playwright caches), from the repo root:

```bash
~/Library/Caches/ms-playwright/chromium_headless_shell-*/chrome-headless-shell-mac-arm64/chrome-headless-shell --window-size=1600,1000 --timeout=540000 --disable-web-security --dump-dom "file://$PWD/.claude/skills/design-artifacts/render_check.html"
```

It takes about four minutes, so give the call the longest timeout. It prints the page with the report in its `<pre>`; the exit code says nothing about failed checks. `did not end` there means that the script has an error (the console lines above it name it) or that the checks took more than nine minutes. Do not add `--virtual-time-budget`: such a run ends in seconds, but its clock does not wait for the frames, and 14 of 19 runs failed at random (2026-12-17).

The kit page (`ui_kits/desktop/index.html`) runs every kit file twice: first its block in `_ds_bundle.js`, then the source. So a kit file's top level may only assign to `window`; a side effect there (patching a prototype, adding a listener) must guard itself to run once.

## F. Changing the app design (the click dummy)

Edit the prototype in `design/` (`app-float.jsx`, `graph-*.jsx`, `inspector.jsx`, `settings.jsx`, `float.css`, …; `design/CLAUDE.md` holds the project's own notes), then show it: `preview_start` `design-preview` and open `JJ Desktop Client Floating.html`. A change that belongs to the system (a token, a component, a rule) also goes into `design_system/` with a numbered entry in `design/DESIGN-SYSTEM-SYNC.md`, then A — the same two-step habit as in Claude Design, without the ZIPs. The old copies of the prototype (`JJ Desktop Client.html`, `archive/`, studies) stay reference only.

## Pitfalls

- `x-import` of `GraphEdge` inside an `<svg>` fails in a `.dc.html` artboard; draw graph edges another way.
- The DS page shows no editor (read-only on purpose): token or component edits made there would split from the repo.
- `tokens.json` is a mirror for the editor's Theme menu; the values that render come from `components/bundle.css`. Both are generated from the same CSS by the script.
