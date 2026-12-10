---
title: 'Tidy the design system: bundle hashes, the kit''s TOML error position, no real address in the kit'
type: bugfix
ticket: '89'
created: '2026-12-10'
status: done
baseline_revision: 'b7ee14d4fb3639868be291e83cd7082d9927fe48'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: []
deferred:
  - summary: >-
      Three DS cards outside the kit still carry the git author's real address ralph@dasralph.de.
    evidence: |-
      rg finds it in components/forms/forms.card.html:42, components/settings/settings.card.html:57 and
      components/settings/remotes-config.card.html:56 (a [user] file like ZK_FILES.user). Ticket item 3 and its
      verify line scope the fix to the kit; Ralph's decision (example.com address) would apply here too.
    location: >-
      _bmad-output/implementation-artifacts/design_system/components/settings/remotes-config.card.html:56
    severity: low
    resolved: >-
      2026-12-10 — fixed (plan-14-89-closing-run, commit 275809ce): the three cards use an example.com address.
  - summary: >-
      The remotes-config card's inline TOML check has the same error-position fault zkCheckToml had.
    evidence: |-
      remotes-config.card.html:83 computes `const s = t.indexOf(m[0]) + m[0].length - m[1].length`, so an
      identical text on an earlier line (a comment) takes the error. Pre-existing; the fix is `m.index`. Cards are
      not in _ds_bundle.js, so no block rewrite is needed.
    location: >-
      _bmad-output/implementation-artifacts/design_system/components/settings/remotes-config.card.html:83
    severity: low
    resolved: >-
      2026-12-10 — fixed (plan-14-89-closing-run, commit 275809ce): the card places the TOML error at m.index.
  - summary: >-
      bundle_check.js does not compare the header's sourceHashes, so they drift again after the next hand rewrite.
    evidence: |-
      SKILL.md section E only says to update the hash entry by hand; 12 entries had gone stale that way. This run
      checked them with a scratchpad script (sha256 of each source, first 12 hex digits, against the header). The
      fix edits .claude/skills/design-artifacts/ (agent-context files), outside this story's scope.
    location: >-
      .claude/skills/design-artifacts/bundle_check.js
    severity: low
    resolved: >-
      2026-12-10 — fixed (Ralph's go, commit 6519808e): bundle_check.js reports and fixes stale sourceHashes; SKILL.md section E says so.
  - summary: >-
      bundle_receive.ts keeps running for its full 180 s after a successful write and then prints "timeout, nothing received".
    evidence: |-
      Seen in this run: "wrote 595876 chars …" followed by "timeout, nothing received"; the setTimeout is never
      cleared. The write is correct, the message misleads. Also seen: the receiver and the check, sent in one
      message, ran one after the other, so the check's 60 s of POST retries missed the receiver; a page timer that
      retries the POST, started before the receiver, worked (SKILL.md section E describes the one-message way).
    location: >-
      .claude/skills/design-artifacts/bundle_receive.ts:25
    severity: low
    resolved: >-
      2026-12-10 — fixed (Ralph's go, commit 6519808e): the receiver clears its timeout after the write (exit after 1 s); the check posts from a page timer, so the receiver starts after it.
---

<intent-contract>

## Intent

**Traces:** R15

**Problem:** The design system's repo files keep three small faults after Story 14.87's closing run: 12 stale `sourceHashes` entries in the header of `_ds_bundle.js`; `zkCheckToml` in the kit places a TOML error at the first identical text of the line (`text.indexOf(m[0])`), which can sit on an earlier line such as a comment; the kit carries the git author's real address `ralph@dasralph.de` (and `alice@dasralph.de` on the same domain).

**Approach:** Place the error at `m.index`; swap the real-domain addresses in the kit (`dialogs.jsx`, `data.js`) for `example.com` ones, keeping the kit's example name "Ralph Stein"; recompile the two changed blocks with `bundle_check.js` + `bundle_receive.ts`; set every header hash to the first 12 hex digits of its source's sha256.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: the kit's green zoom button (decided, stays); publishing to claude.ai (Ralph's, after the loop); rewriting bundle blocks by hand or touching blocks other than the changed sources'; other files outside `_bmad-output/implementation-artifacts/design_system/`.

</intent-contract>

## Implementation Notes

Oneshot: three string edits in two kit sources, two compiled blocks regenerated by the existing tool, and 12 hash values in one header line.

- `ui_kits/desktop/dialogs.jsx` `zkCheckToml`: `const start = m.index + m[0].length - m[1].length;`.
- Addresses: `dialogs.jsx` lines 167 (`alice@dasralph.de`), 212 (`ZK_FILES.user`), 236 (General page state); `data.js` line 146 (`ZK_DATA.email`, the kit's only other one). The name "Ralph Stein" is the kit's example name everywhere (`data.js` `me`, the cards), not the git author's.
- Bundle: preview `design-system-preview` (http://localhost:8767/), receiver in the foreground, `window.DS_FIX = true` + `bundle_check.js` in `javascript_tool` in the same message; rerun without `DS_FIX` until `differing 0`. Then compare every header hash with `shasum -a 256` of its source and edit the stale ones.

Done (implementation):
- Files touched: `ui_kits/desktop/dialogs.jsx` (4 lines), `ui_kits/desktop/data.js` (1 line), `_ds_bundle.js` (the 5 matching compiled lines and 12 header hashes). Nothing else.
- Surprise: the receiver and the check, sent in one message, ran one after the other here (the receiver waited its 180 s alone, then the check's 60 s of POST retries found no one). What worked: the page computes the new bundle, keeps it on `window`, and a page timer retries the POST every second; then the receiver runs in the foreground and gets it at once. The receiver also keeps waiting for its 180 s timeout after a successful write and then prints "timeout, nothing received" (its timer is not cleared) — cosmetic, the write had happened (deferred).
- The bundle diff is exactly the five source lines that changed (the old addresses and the `indexOf` line); the two recompiled blocks are otherwise byte-identical to before.
- Kit page `ui_kits/desktop/index.html` loads with `__errors` empty and `ZK_DATA.email` reading `ralph@example.com`.
- The name "Ralph Stein" stays: it is the kit's example name throughout (`data.js` `me`, revset `mine()`, the cards), not the git author's. "Alice Sralph" stays too (made up); only its real-domain address changed.
- Outside the kit, three DS cards still carry `ralph@dasralph.de` (`components/forms/forms.card.html:42`, `components/settings/settings.card.html:57`, `components/settings/remotes-config.card.html:56`); the ticket scopes item 3 to the kit, so they go to `deferred:`.

## Plan Change Log

## Review Triage Log

### 2026-12-10 — Review pass
- verdicts: 14 findings — high 0, medium 0, low 10, false 4, maybe-false 0
- findings:
  - `[low]` `[reject]` verification-gap (other): `deferred: []` while the notes defer the three cards — plan bookkeeping, no code defect; the `deferred:` list is written at this review step.
  - `[low]` `[defer]` intent-alignment: three DS cards outside the kit still hold `ralph@dasralph.de` — pre-existing; the ticket's item 3 and verify line scope the kit; deferred with locations.
  - `[false]` `[reject]` intent-alignment: "Ralph Stein" may still be the author's name — the git author is "Ralph Bergmann"; "Ralph Stein" is the kit's example name everywhere (`data.js` `me`, the cards), and the ticket asks for an example name "as the rest of the kit does".
  - `[low]` `[reject]` intent-alignment: the witness runs the source function in Node, not the kit page or the compiled block — the ticket names "a small script run on the kit source" as an accepted witness; the compiled block is shown equal to the source by `bundle_check.js`, and it differs from before only in the one line.
  - `[low]` `[reject]` blind-hunter: `deferred: []` contradicts the notes — same as the first row; written at this step.
  - `[low]` `[defer]` blind-hunter: `remotes-config.card.html:83` has its own copy of the `indexOf(m[0])` fault — confirmed by `rg`; pre-existing, in a card outside the kit; deferred.
  - `[low]` `[defer]` blind-hunter: nothing keeps the hashes from drifting again (`bundle_check.js` does not compare them) — pre-existing; the fix edits `.claude/skills/design-artifacts/` (agent-context); deferred.
  - `[low]` `[reject]` blind-hunter: the witness and hash scripts live in the scratchpad — the plan records the witness input (`# x = bad` above `x = bad`), the failure (start 6, want 14) and the hash rule (sha256, first 12 hex digits); the ticket asks for no durable test.
  - `[false]` `[reject]` blind-hunter: the plan has no review sections — they are written by this review step, after the lenses ran.
  - `[false]` `[reject]` blind-hunter: the plan narrows item 3 by keeping "Ralph Stein" and `git@github.com:ralph/myapp.git` — the name is the kit's example name (above); the remote URL is a made-up repository path, not a personal address.
  - `[low]` `[reject]` blind-hunter: the address stays in the published artifact and the git history — publishing is Ralph's after the loop (dispatch); a history rewrite was not asked. Named under residual risks.
  - `[low]` `[reject]` blind-hunter: the TOML fix is not shown in the kit's config editor — the ticket accepts a script on the kit source as the witness.
  - `[low]` `[reject]` blind-hunter: the 9 `equivalent` blocks are not explained — `bundle_check.js` defines it (whitespace or string escapes only); they were equivalent before this run too (14.87's run listed 11), and the story asks for `differing 0`.
  - `[false]` `[reject]` blind-hunter: CRLF input moves the error's end one character too far — in JS `.` does not match `\r` and the multiline `$` matches before `\r`, so `(\S.*)` stops before it (the edge-case lens reached the same result).

## Auto Run Result

Status: built

**Summary.** The kit's `zkCheckToml` places a TOML error at the regex match (`m.index`), so a comment with the same text above the bad line no longer takes the error. The kit's real-domain addresses (`ralph@dasralph.de` in `ZK_FILES.user`, the General page state and `ZK_DATA.email`; `alice@dasralph.de` in the Projects footer) read `@example.com`. The two changed blocks of `_ds_bundle.js` were recompiled with `bundle_check.js` and `bundle_receive.ts`, and all 12 stale `sourceHashes` entries now match their sources.

**Files changed.**
- `_bmad-output/implementation-artifacts/design_system/ui_kits/desktop/dialogs.jsx` -- `m.index` in `zkCheckToml`; three addresses to `example.com`.
- `_bmad-output/implementation-artifacts/design_system/ui_kits/desktop/data.js` -- `ZK_DATA.email` to `ralph@example.com`.
- `_bmad-output/implementation-artifacts/design_system/_ds_bundle.js` -- the five matching compiled lines; 12 header hashes.

**Review.** 14 findings: 0 patches, 4 deferred (the three cards' address, the card's own TOML position fault, no hash comparison in `bundle_check.js`, the receiver's uncleared timer), 10 rejected with the reasons in the triage log.

**Follow-up review recommended:** false (no patched entries).

**Verification.** See the verification notes: witness red (start 6, want 14) then green; `stale 12` then `stale 0`; `differing 2` then `differing 0`; no `dasralph` in the kit or the bundle; `node --check` passes; the kit page loads with no bundle errors. No Rust or Dart files changed; the gate was not run (gate rule).

**Residual risks.** The real address stays in the published claude.ai design system until Ralph republishes it (design-artifacts A and B), in three DS cards (deferred), and in the git history. The TOML fix was checked on the source function, not by typing into the kit's config editor.

## Verification

**Commands:**
- `node /private/tmp/claude-502/s/723464806817/scratchpad/toml_witness.mjs` -- expected: red before the fix (start 6, want 14), green after
- `bundle_check.js` in the Browser pane -- expected: last line `differing 0`
- `node /private/tmp/claude-502/s/723464806817/scratchpad/hash_check.mjs` -- expected: `stale 0`
- `rg -i dasralph _bmad-output/implementation-artifacts/design_system/ui_kits _bmad-output/implementation-artifacts/design_system/_ds_bundle.js` -- expected: no match
- `node --check` on the bundle -- expected: success

**Verification notes (run 2026-12-10):**
- `toml_witness.mjs`: before the fix `start 6 end 9 want 14 17` / `FAIL: error not at the second line's value` (exit 1); after `start 14 end 17 want 14 17` / `PASS`.
- `hash_check.mjs`: before `entries 77, stale 12` (the ticket's 12: DiffHunk, FileRow, Chip, ConfirmDialog, GraphEdge, PushDialog, GraphSearch, ImmutablePage, SettingsPage, data.js, dialogs.jsx, layout.js); after `entries 77, stale 0`.
- `bundle_check.js`: after the source edits `blocks 77, differing 2` (data.js, dialogs.jsx); after the rewrite `blocks 77, differing 0` (9 `equivalent`, the rest `identical`).
- `rg -i dasralph` over `ui_kits/` and `_ds_bundle.js`: no match. `rg -i '</script|<!--'` over the bundle: no match. `node --check _ds_bundle.js`: exit 0.
- Kit page load: `__errors` `[]`.
- No Rust, Dart or FFI file changed, so no cargo or Dart check applies; the gate is not run (gate rule).

**Witnesses:**
- `toml_witness.mjs` (scratchpad script run on the kit source, as the ticket allows): `if (r.error.start !== want …)` failed with start 6, want 14 — the error sat on the comment line `# x = bad` above the bad line `x = bad`.
- Items 1 and 3 change no behaviour (header metadata nothing reads; mock data text): checked by `hash_check.mjs` (`stale 0`), `bundle_check.js` (`differing 0`) and the `rg` search.
