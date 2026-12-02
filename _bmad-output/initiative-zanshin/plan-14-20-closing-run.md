---
title: 'Story 14.20 closing run: DS ImmutablePage writes what the app writes; splash configure failure'
type: bugfix
ticket: ''
created: '2026-12-02'
status: built
baseline_revision: 'ff7205f2d29a0dd1aa92057657a1f7edd9af4135'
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
      The DS ImmutablePage Result well shows a "trunk()" = … line when the trunk is not main; the app's Result well shows only [revset-aliases] and "immutable_heads()".
    evidence: |-
      ImmutablePage.jsx and its _ds_bundle.js block print '"trunk()" = ' + zsTomlStr(trunkName) when trunkName !== "main" (ImmutablePage.toml does the same, with the raw name, not the revset symbol History › Trunk writes); app/lib/src/features/settings/settings_immutable_page.dart _ResultWell shows only the immutable_heads line. Pre-existing demo design, not part of the closing items; dropping the line changes what the card shows, a DS design choice.
    location: >-
      _bmad-output/implementation-artifacts/design_system/components/settings/ImmutablePage.jsx (Result pre, ImmutablePage.toml)
    severity: low
    resolved: >-
      2026-12-02 — fixed (commit 45a23163, Ralph's call): the Result well and ImmutablePage.toml show no "trunk()" line.
---

<intent-contract>

## Intent

**Problem:** Two items Story 14.20 ("what a page writes is what jj reads", commit ff7205f2) deferred. (1) The DS demo `ImmutablePage.jsx` composes bookmark chips bare with its own loose symbol rule (`zsImmSym`), wraps a custom revset in parentheses and quotes TOML with the old `zsTomlStr`, so the card's Result line and its tag warning show other bytes than the app writes (`c++20` instead of `present("c++20")`). (2) A splash window that `SplashWindowController.create` makes and then fails to configure might stay on screen undismissed (unverified).

**Approach:** (1) Port the app's rules into the demo: chips as `present(<jjRevsetSymbol(name)>)`, the custom revset appended as typed, TOML strings as `tomlString` writes them, the warning sentence with the quoted symbol; rewrite the matching `_ds_bundle.js` block by hand (design-artifacts § E) and add a readme Sync line. (2) Settle by reading the engine: if no window can be on screen when `configure` throws, reject.

</intent-contract>

## Tasks & Acceptance

**Execution:**
- [x] `_bmad-output/implementation-artifacts/design_system/components/settings/ImmutablePage.jsx` -- `zsImmSym` = `jjRevsetSymbol` (revset.pest identifier, else `revsetStringLiteral`), `zsTomlStr` = `tomlString`, chips `present(…)`, custom bare, warning uses `zsImmSym(b)` -- the card shows what the app sends
- [x] `_bmad-output/implementation-artifacts/design_system/_ds_bundle.js` -- the ImmutablePage block by hand to match
- [x] `_bmad-output/implementation-artifacts/design_system/readme.md` -- a dated Sync line
- [x] Item 2 -- read `splash_window_controller.dart`, `zanshin_window_host.dart` and the engine's `createDialogWindow`; record the outcome

**Acceptance Criteria:**
- Given a bookmark chip `c++20` that a tag shares, when the card renders, then the Result line reads `'builtin_immutable_heads() | present("c++20")'` and the warning reads `jj reads present("c++20") as the tag.`

## Implementation Notes

Oneshot: about 30 changed lines in the DS demo and its bundle block, plus a code reading for item 2.

- Item 1 is real: the demo wrote chips bare (`c++20`), wrapped a custom revset with a space or operator in parentheses (the app appends it as typed: `|` binds loosest), quoted TOML with `"…"` unless the text held `"` (so `a\b` came out as an invalid basic string), and spelled the tag warning `present(c++20)`. `ImmutablePage.jsx` now ports `jjRevsetSymbol` / `revsetStringLiteral` (`zsImmSym`, `\p{XID_Continue}` with the `u` flag) and `tomlString` (`zsTomlStr`); the bundle block is rewritten by hand to match (design-artifacts § E); readme Sync line added. The card's caption (`present(v1.4.2)`, a plain identifier) stays. Review: `ImmutablePage.prompt.md`'s warning sentence spelled `present(‹name›)`; it now says `present(‹symbol›)` with the `present("c++20")` example, and that the custom revset is written as typed. The JSX and bundle comments cite `dsl/src/revset_parser.rs` / `dsl/src/revset.pest @ v0.47.1`.
- The custom-revset parentheses are part of item 1's evidence ("the card's Result line can show other bytes than the app sends"): the card's own demo custom revset `description(glob:"hotfix:*") | heads(remote_bookmarks())` came out in parentheses.
- Not published to the DS artifact (design-artifacts § A/B): publishing is an outside action this unattended run leaves to Ralph, as the earlier 2026-12-02 readme lines do.
- Item 2 is rejected after reading the code. `SplashWindowController.create` builds the controller (engine `createDialogWindow`, `FlutterWindowController.mm`: a hidden NSWindow whose `onFirstFrame` block is what calls `setIsVisible:` / `makeKeyAndOrderFront:`), then awaits `configure`. When `configure` throws, `ZanshinWindowHost.openSplash` throws before `_present`, so no `View` ever renders into that FlutterView, no first frame is presented and the window is never shown. Nothing is on screen, so nothing needs dismissing, and `_openMain` still opens the main window (it awaits `_splashOpening`, which never fails). What stays is a hidden, never-shown native window: it is not in `AppWindows` (not part of the exit rule), and `configure` can only fail on a programming error (the runner's handler answers `bad-args` or the channel is missing; runner and Dart ship together). Destroying it on failure needs a live engine to witness, which no widget test has.

## Plan Change Log

## Review Triage Log

### 2026-12-02 — Review pass
- verdicts: 16 findings — high 0, medium 0, low 10, false 6, maybe-false 0
- findings:
  - `[low]` `[defer]` blind: the Result well adds a `"trunk()" = …` line for a non-main trunk the app's Result well never shows — pre-existing demo design, not one of the closing items; deferred (frontmatter `deferred`).
  - `[low]` `[patch]` blind: `ImmutablePage.prompt.md` still spells the warning `present(‹name›)` and omits the custom revset written as typed — sentence now `present(‹symbol›)` with the `present("c++20")` example, "joined with `|` and written as typed".
  - `[low]` `[reject]` blind: the card's demo data (`release/1.1.0-rc1`, `v1.4.2`) never shows the quoted form — a viewer meets the rule only with a non-identifier name; changing the card's demo data and caption is beyond a direct correction, and the witness covers the quoted path.
  - `[low]` `[reject]` blind: the witness lives in the scratchpad, so nothing stops JSX and bundle drifting — the repo has no JS test harness for the DS; adding one is new tooling, not a direct correction.
  - `[false]` `[reject]` blind: plan ticks and logs empty mid-review — names no code defect; filled at finalize.
  - `[low]` `[reject]` blind: item 2's hidden leftover window should be deferred — recorded under Auto Run Result as the rejection reason; it is never shown, outside the exit rule, reachable only by a programming error, and a fix cannot be witnessed without a live engine.
  - `[low]` `[patch]` blind: the readme Sync line's quoting summary left out other control characters and `'` — reworded to the code's three branches.
  - `[low]` `[patch]` blind: the ported rule cites no jj version — JSX and bundle comments now cite `dsl/src/revset_parser.rs` / `dsl/src/revset.pest @ v0.47.1` (checked at the tag: `identifier_part ~ (("." | "-"+ | "+") ~ identifier_part)*`, `format_symbol` at line 727).
  - `[false]` `[reject]` blind: Reset shows whenever the set differs, the app only with a repo value — the demo has no config layers; any non-default demo config is the repo's value, so the two conditions agree.
  - `[low]` `[defer]` edge: same root cause as the trunk-line row (unquoted trunk name in a line the app does not show) — grouped with it, deferred.
  - `[false]` `[reject]` verification-gap: no gaps filed — nothing to act on.
  - `[low]` `[reject]` intent: publish to the DS artifact not done (reading 1c) — publishing is design-artifacts § A, an outside action this unattended run leaves to Ralph, as the other 2026-12-02 Sync lines say; the source fix is complete.
  - `[low]` `[reject]` intent: witness runs on the bundle, not the JSX — the two blocks are line-for-line the same logic (diff read); same drift concern as the scratchpad row.
  - `[false]` `[reject]` intent: no "Witnesses" heading — a plan-only gap; added under Verification at finalize.
  - `[false]` `[reject]` intent: dropping the custom-revset parentheses goes past the named defects — it is the intent's own evidence ("the card's Result line can show other bytes than the app sends"); the card's custom revset was affected.
  - `[false]` `[reject]` intent: item 2's evidence is engine-side and not run — the engine source shows a dialog window is made visible only in `onFirstFrame`, which needs a rendered `View`; `_present` never runs on a failed `create`.

## Verification

**Commands:**
- `node <scratchpad>/imm_witness.mjs _bmad-output/implementation-artifacts/design_system/_ds_bundle.js` -- expected: `all passed` (red before the change)
- `flutter test test/design` in `packages/zanshin_ui` (DS parity) and `flutter test test/widgetbook/ds_manifest_parity_test.dart test/macos/runner_chrome_assets_test.dart` in `app` -- expected: green (the tests that read `design_system/`)

**Checks run:**
- `node <scratchpad>/imm_witness.mjs _bmad-output/implementation-artifacts/design_system/_ds_bundle.js` — before the change: 8 failed; after: `all passed` (again after the review patches).
- The bundle parses (`new Function` over everything after the header line) and holds no `</script` or `<!--`.
- `packages/zanshin_ui`: `flutter test test/design` — 80 passed. `app`: `flutter test test/widgetbook/ds_manifest_parity_test.dart test/macos/runner_chrome_assets_test.dart` — 9 passed. Both re-run after the review patches, green.
- No Dart, Rust or FFI source changed, so no analyze, format, cargo or codegen step applies. Full gate not run (gate rule).

**Witnesses:** the DS has no JS test harness, so the witness is a Node script kept in the scratchpad (`imm_witness.mjs`), which runs the ImmutablePage block of `_ds_bundle.js` in a VM with a stub React and checks `ImmutablePage.expr` / `.toml` and the rendered chip's `warning` against the app's rules. Red before the change, for example:
- `FAIL "builtin_immutable_heads() | c++20" !== "builtin_immutable_heads() | present(\"c++20\")"`
- `FAIL "[revset-aliases]\n\"trunk()\" = \"a\\b\"\n…" !== "[revset-aliases]\n\"trunk()\" = 'a\\b'\n…"`
- `FAIL warning "A tag is named c++20 too. jj reads present(c++20) as the tag." !== "… present(\"c++20\") as the tag."`
- `FAIL "builtin_immutable_heads() | (description(glob:\"hotfix:*\") | heads(remote_bookmarks()))" !== "builtin_immutable_heads() | description(glob:\"hotfix:*\") | heads(remote_bookmarks())"`

Item 2 changes no behaviour (rejected after reading the code).

## Auto Run Result

Status: built

**Items:**
1. Fixed — dfff46b7177e5ebc58a753b0f43facdf6a62cd98. The DS `ImmutablePage` demo writes a chip as `present(<name>)` with the name quoted as jj's `format_symbol` quotes it, appends the custom revset as typed, quotes TOML as the app's `tomlString` does, and names the quoted symbol in the tag warning; the `_ds_bundle.js` block, `ImmutablePage.prompt.md` and a readme Sync line follow. Not published to the DS artifact (design-artifacts § A/B left to Ralph).
2. Rejected — no window is on screen when `configure` fails. The engine creates the dialog window hidden and shows it only in its `onFirstFrame` block (`FlutterWindowController.mm` `createDialogWindow`); `SplashWindowController.create` throws at `configure`, so `ZanshinWindowHost.openSplash` never reaches `_present`, no `View` renders and no first frame comes. `_openMain` still opens the main window. The only residue is a hidden, never-shown native window outside `AppWindows`, reachable only by a programming error (the runner answers `bad-args` or the channel is missing); destroying it cannot be witnessed without a live engine, so the extra code is not worth it.

**Files changed:**
- `_bmad-output/implementation-artifacts/design_system/components/settings/ImmutablePage.jsx` — the app's symbol, TOML and compose rules.
- `_bmad-output/implementation-artifacts/design_system/_ds_bundle.js` — the ImmutablePage block by hand.
- `_bmad-output/implementation-artifacts/design_system/components/settings/ImmutablePage.prompt.md` — the warning's quoted symbol; the custom revset as typed.
- `_bmad-output/implementation-artifacts/design_system/readme.md` — the 2026-12-02 Sync line.

**Review:** 16 findings: 3 patched (all low: prompt.md warning sentence, readme quoting wording, version pins in the comments), 2 deferred as one entry (low: the Result well's `trunk()` line the app does not show), 11 rejected (reasons in the Review Triage Log). Follow-up review recommended: false (no high or medium patched).

**Verification:** see Checks run and Witnesses above; all green.

**Residual risks:** the JSX and the bundle block are kept in step by hand and no repo check compares them or tests the demo's rules; the DS artifact on claude.ai still shows the old demo until it is published.
