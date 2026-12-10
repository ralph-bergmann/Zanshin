---
title: 'Story 14.89 closing run: example.com address in three DS cards, the remotes-config card''s TOML error position'
type: bugfix
ticket: ''
created: '2026-12-10'
status: built
baseline_revision: 'ad0a5ea5f51cc37be7d91bc8434932064d639564'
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
      The remotes-config card's inline TOML check uses a narrower regex than the kit's zkCheckToml.
    evidence: |-
      remotes-config.card.html:83 matches `/^[\w.-]+ = (?!["'\[{]|true|false|\d)(\S+)/m`; the kit's
      (ui_kits/desktop/dialogs.jsx:230) is `/^[\w."-]+ *= *(?!["'[{]|true\b|false\b|-?\d)(\S.*)$/m`. So the card
      skips quoted keys and `x=bad`, accepts `x = trueish`, flags `x = -1`, and marks only the first word of a
      multi-word value. Pre-existing; this run's items name only the error position. The fix is copying the
      kit's regex into the card (one line).
    location: >-
      _bmad-output/implementation-artifacts/design_system/components/settings/remotes-config.card.html:83
    severity: low
    resolved: >-
      2026-12-10 — fixed (Ralph's go, commit 6519808e): the card uses the kit's regex; five cases checked against the old one, all wrong before, right after.
---

<intent-contract>

## Intent

**Problem:** Story 14.89's run deferred two faults in DS cards outside the kit. (1) `components/forms/forms.card.html:42`, `components/settings/settings.card.html:57` and `components/settings/remotes-config.card.html:56` still show the git author's real address. (2) The remotes-config card's inline TOML check (`remotes-config.card.html:83`, the `onSave` of `ConfigFilePage`) places the error at `t.indexOf(m[0])`, so an identical text on an earlier line (a comment) takes the error.

**Approach:** (1) Replace the address with `ralph@example.com`, as the kit now does (Ralph's decision, 2026-12-10). (2) Compute the error start from `m.index`, as the kit's `zkCheckToml` does since Story 14.89. Cards are not in `_ds_bundle.js`, so no bundle block changes.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: publishing to claude.ai (Ralph's, after the loop); touching Story 14.89's kit or bundle; files outside the three cards named above.

</intent-contract>

## Implementation Notes

Oneshot: three one-line string edits and one changed expression in three card files.

- Address: `forms.card.html:42` and `settings.card.html:57` (`TextField defaultValue`), `remotes-config.card.html:56` (`FILE`, the `[user]` text). The example name "Ralph Stein" stays (the kit's example name).
- TOML: `remotes-config.card.html:83` `const s = m.index + m[0].length - m[1].length;`.
- Witness for the TOML fix: a scratchpad Node script that reads the card, extracts the `onSave` arrow function's text and runs it on `# x = bad` above `x = bad`; the error must start at the second line's value (14), not the comment's (6). Red before the edit, green after.

Done (implementation):
- Files touched: `components/forms/forms.card.html` (1 line), `components/settings/settings.card.html` (1 line), `components/settings/remotes-config.card.html` (2 lines). Nothing else.
- Besides the source-level script, the TOML fix was witnessed at the control: in the card page (design-system preview), the config editor's text set to `# x = bad\nx = bad\n`, Save clicked, the error line read back. With the fix taken back for that one run it read "line 1, column 7" (the comment); with the fix, "line 2, column 5".
- `rg -i dasralph` over the whole design system finds nothing now.

## Plan Change Log

## Review Triage Log

### 2026-12-10 — Review pass
- verdicts: 16 findings — high 0, medium 0, low 13, false 3, maybe-false 0
- findings:
  - `[low]` `[defer]` blind-hunter: the card's TOML regex still differs from the kit's (quoted keys, `x=bad`, `trueish`, `-1`, first word only) — confirmed by reading line 83 against `dialogs.jsx:230`; pre-existing, and the intent limits this run to the position fault ("exactly these items, nothing else"); deferred.
  - `[low]` `[reject]` blind-hunter: no Witnesses list and no recorded outcomes in the plan — plan bookkeeping, no code defect; written at Finalize of this step.
  - `[low]` `[reject]` blind-hunter: the witness script lives in the scratchpad, no lasting guard — the repo has no harness that runs card scripts (verification-gap lens confirmed); the plan records the input (`# x = bad` above `x = bad`) and the assertion (start 14, end 17), enough to rebuild it.
  - `[low]` `[reject]` blind-hunter: `deferred: []` hides the claude.ai republish — publishing is Ralph's after the loop (dispatch); named under residual risks instead.
  - `[false]` `[reject]` blind-hunter: the triage log is empty — it is written by this review step, after the lenses ran.
  - `[low]` `[reject]` blind-hunter: the address check covers only the design system — the intent scopes item 1 to the DS cards; planning documents quoting the deferred finding and the git history were not asked.
  - `[false]` `[reject]` blind-hunter: `ticket: ''` is empty — the dispatch says this is not a ticket from the tree; the template leaves `ticket` empty outside it.
  - `[low]` `[defer]` edge-case-hunter: `x = -1`, `+1`, `inf`, `nan` refused — same root cause as the first row (the card's narrower regex); pre-existing; deferred with it.
  - `[low]` `[defer]` edge-case-hunter: `x = trueish` passes — same root cause; deferred with it.
  - `[low]` `[defer]` edge-case-hunter: `x=bad`, extra spaces, indented or quoted keys not checked — same root cause; deferred with it.
  - `[low]` `[defer]` edge-case-hunter: only the first word of a multi-word value is marked — same root cause; deferred with it.
  - `[low]` `[reject]` edge-case-hunter: `k = v` inside a multi-line string or array is flagged — pre-existing in a demo card's mock check (the kit's check has the same limit); handling it needs multi-line string tracking, more than a direct correction, for a case a design card does not meet.
  - `[low]` `[reject]` verification-gap (other): no "Witnesses" list in the plan — same as the second row; written at Finalize.
  - `[low]` `[reject]` intent-alignment: the reproducible witness is source-level; the control-level check is not rerunnable — the control check was run red and green in the preview (typed into the editor, clicked Save, read "line 1, column 7" / "line 2, column 5"); cards have no test harness to keep it.
  - `[low]` `[reject]` intent-alignment: no Auto Run Result, Witnesses or outcomes recorded yet — written at Finalize of this step.
  - `[false]` `[reject]` intent-alignment: the card's regex still differs from the kit's (reading R2b) — the auditor itself rates it no defect against the intent's wording; the gap is deferred under the first row.

## Auto Run Result

Status: built

**Items.**
1. Fixed (275809ce3ca662e50214a9651fb7ac49aa1528b7): `ralph@example.com` in `forms.card.html:42`, `settings.card.html:57` and the `[user]` text of `remotes-config.card.html:56`.
2. Fixed (275809ce3ca662e50214a9651fb7ac49aa1528b7): `remotes-config.card.html:83` computes the error start from `m.index`.

**Summary.** The three DS cards outside the kit no longer carry the real address, and the remotes-config card's config editor marks a TOML error on the line the check matched, not on an earlier comment with the same text.

**Files changed.**
- `_bmad-output/implementation-artifacts/design_system/components/forms/forms.card.html` -- the Email field's example address.
- `_bmad-output/implementation-artifacts/design_system/components/settings/settings.card.html` -- the Email row's example address.
- `_bmad-output/implementation-artifacts/design_system/components/settings/remotes-config.card.html` -- the `[user]` file's address; `m.index` in the `onSave` check.

**Review.** 16 findings: 0 patches; 1 deferred entry (4 edge-case rows and 1 blind-hunter row, one root cause: the card's TOML regex is narrower than the kit's); 11 rejected with the reasons in the triage log (3 of them false).

**Follow-up review recommended:** false (no patched entries; 0 high, 0 medium, 0 low patched).

**Verification.** See the verification notes. No Rust, Dart or FFI file changed, so no cargo or Dart check applies; the gate was not run (gate rule).

**Residual risks.** The published claude.ai design system shows the real address until Ralph republishes it (after the loop); the git history keeps it. The card's TOML check stays narrower than the kit's (deferred).

## Verification

**Verification notes (run 2026-12-10):**
- `card_toml_witness.mjs`: before the fix `start 6 end 9 want 14 17` / `FAIL: error not at the second line's value` (exit 1); after `start 14 end 17 want 14 17` / `PASS` (exit 0).
- Card page, design-system preview: editor text set to `# x = bad\nx = bad\n`, Save clicked. Fix taken back: "Not saved: line 1, column 7", gutter marks line 1. Fix restored: "Not saved: line 2, column 5", gutter marks line 2.
- `rg -i dasralph _bmad-output/implementation-artifacts/design_system`: no match (exit 1).
- The three cards load in the preview with no console errors; the settings and forms cards' Email fields read `ralph@example.com`; the remotes-config card shows it in the config editor.
- No Rust, Dart or FFI file changed: no cargo or Dart check applies. Gate not run (gate rule).

**Witnesses:**
- `card_toml_witness.mjs` (scratchpad script running the card's `onSave` on `# x = bad` above `x = bad`): `if (r.error.start !== want …)` failed with start 6, want 14.
- Config editor in `remotes-config.card.html` (typed text, clicked Save, read the error line): read "line 1, column 7" without the fix, want line 2.
- Item 1 changes no behaviour (example text only): checked by `rg` and the card loads.

**Commands:**
- `node /private/tmp/claude-502/s/723464806817/scratchpad/card_toml_witness.mjs` -- expected: red before the fix (start 6, want 14), green after
- `rg -i dasralph _bmad-output/implementation-artifacts/design_system` -- expected: no match
- Load `components/settings/remotes-config.card.html`, `components/settings/settings.card.html` and `components/forms/forms.card.html` in the design-system preview -- expected: render with no console errors
