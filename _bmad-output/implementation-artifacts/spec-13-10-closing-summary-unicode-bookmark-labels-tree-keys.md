---
title: 'Story 13.10 closing run — Immutable summary, TOML unicode escapes, bookmark Undo labels, Projects tree keys'
type: 'chore'
created: '2026-11-30'
status: 'done'
baseline_revision: '2ad7b70520b8f69082e85525555de7b8074ad706'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-13-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Five items Story 13.10's run deferred, each verified against the current code: (1) no test calls `immutableSummary` (`settings_project_tab.dart:33`); (2) no test feeds `tomlStringValue` a `\u`/`\U` escape, so `_writeUnicodeEscape`'s return value is unchecked; (3) `_writeUnicodeEscape` throws a `RangeError` on a signed code (`\u-001`, since `int.tryParse` accepts a sign) or a `\U` code point above 0x10FFFF; (4) no test asserts the `actionName` of `GraphBookmarkCreate`/`Delete`/`Move`/`Rename`; (5) no test sends a `KeyRepeatEvent` Return to a Projects tree group or → on a project row.

**Approach:** Tests for 1, 2, 4 and 5. For 3, accept only exactly-`length` hex digits (no sign, no whitespace) whose value is ≤ 0x10FFFF; anything else keeps the escape as written, as invalid digits already do, with a test.

## Boundaries & Constraints

**Always:**
- Expected strings come from `app_en.arb` (via `AppLocalizationsEn` / `platformStrings()`), not copied guesses.
- New test code passes `cargo make --allow-private test-dart-analyze` with no new finding; `dart format` the touched files.
- The item 3 fix keeps `_writeUnicodeEscape`'s contract: return the digits consumed, 0 when the escape stays as written.

**Never:** Change `app/lib/` beyond `_writeUnicodeEscape` (item 3). Change an existing test's assertions. Add an `// ignore`, `ignore_for_file` or `exclude`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Summary, all four | `ImmutableHeads()`; with `bookmarks: ['develop']` | `jj’s default (…)`; `jj’s default (…), develop` (not capitalized) | — |
| Summary, partial | `{'tags()','trunk()'}`; `{'untracked_remote_tags()'}` + others + custom | `Trunk, tags`; `Untracked remote tags, other people’s changes, a custom revset` | — |
| Summary, none | `builtins: {}`, custom `' '` | `Only root()` | — |
| Summary, bookmark first | `builtins: {}`, bookmarks `['develop','release']`, custom `x` | `develop, release, a custom revset` (not capitalized); custom only → `A custom revset`; others first → `Other people’s changes, develop` | — |
| `\u` / `\U` | `"café"`, `"\U0001F600"` | `café`, `😀` | — |
| Invalid / signed / too big | `"\uZZZZ"`, `"\u-001"`, `"\u+0041"`, `"\UFFFFFFFF"`, `"\u00"` (short) | escape kept verbatim, rest of string intact | no `RangeError` |
| Bookmark Undo labels | Create `['a','b']`, Delete `['a']`, Move `['a']`, Rename `('old','new')`, one wrapped in `GraphUndo` | `Create Bookmark a, b`, `Delete Bookmark a`, `Move Bookmark a`, `Rename Bookmark old` | — |
| Held Return | focus on group WORK; key down + one repeat + up | WORK toggles once (collapsed) | — |
| → on project | focus on project `top` | focus and tree unchanged | — |

</intent-contract>

## Code Map

- `app/lib/src/features/settings/settings_project_tab.dart:33-57` -- `immutableSummary` and `_builtinSummaryNames`: names in jj's order, `labelFirst` capitalizes only a localized label. Read-only.
- `app/lib/src/features/settings/immutable_heads.dart:257-297` -- `_unescape` and `_writeUnicodeEscape` (item 3 fix here: `int.tryParse(..., radix: 16)` accepts `+`/`-`; `writeCharCode` throws above 0x10FFFF or below 0).
- `app/test/features/settings/immutable_heads_test.dart:82-89` -- the existing `tomlStringValue` basic-strings test to extend (items 2, 3); add an `immutableSummary` group (item 1), importing `settings_project_tab.dart` and `l10n/app_localizations_en.dart`.
- `app/lib/l10n/app_en.arb:1484-1499, 2466-2481` -- the menu and summary strings.
- `app/lib/src/app/menu/app_menu_model.dart:163-188` -- `_refOrOperationName`, the four bookmark arms. Read-only.
- `app/test/app/menu/app_menu_model_test.dart:519-541` -- the Track/Untrack and forget/tag tests to mirror (item 4); constructors in `app/lib/src/features/graph/graph_actions.dart:481-562`.
- `app/lib/src/features/projects/projects_tree.dart:726-777` -- `_rightKey` (ignored on a project) and `_enterKey` (repeat guard). Read-only.
- `app/test/features/projects/projects_window_test.dart:265-303` -- the "← collapses a group" test; `_Rig.key` at :2360; demo tree at :2366 (Work › (Mobile › MyApp, design-kit), api-server · top · gone).

## Tasks & Acceptance

**Execution:**
- `app/lib/src/features/settings/immutable_heads.dart` -- `_writeUnicodeEscape` takes the code only when the `length` characters are all hex digits and the value is ≤ 0x10FFFF -- item 3.
- `app/test/features/settings/immutable_heads_test.dart` -- `immutableSummary` group; unicode, invalid, signed, too-big and short escapes in the `tomlStringValue` test -- items 1, 2, 3.
- `app/test/app/menu/app_menu_model_test.dart` -- one test naming the four bookmark verbs -- item 4.
- `app/test/features/projects/projects_window_test.dart` -- one test after the "← collapses" test: held ↩ on a group toggles once; → on a project changes nothing -- item 5.

**Acceptance Criteria:**
- Given the tree, when `cargo make --allow-private test-flutter` runs the three touched test files, then all pass and the count is the baseline plus the new tests.
- Given `tomlStringValue('"\\u-001"')` or `'"\\UFFFFFFFF"'`, when called, then it returns the escape verbatim instead of throwing.
- Given `cargo make --allow-private test-dart-analyze` and `dart format --set-exit-if-changed app`, then the total finding count does not rise and nothing changes.

## Spec Change Log

## Review Triage Log

### 2026-11-30 — Review pass
- verdicts: 21 findings — high 0, medium 0, low 14, false 7, maybe-false 0
- findings:
  - `[low]` `[reject]` (edge) a surrogate escape (`\uD800`–`\uDFFF`) still writes a lone surrogate — pre-existing (not item 3's two named cases), no throw, and jj's TOML parser refuses such a config first, so it is reachable only through a hand-broken file; a further range guard for a case nobody meets.
  - `[low]` `[reject]` (blind) surrogates pass `_writeUnicodeEscape` — same as the edge row.
  - `[low]` `[patch]` (blind) the U+10FFFF limit has no boundary case — added `\U0010FFFF` (decodes) and `\U00110000` (kept as written).
  - `[low]` `[patch]` (blind) the held-↩ test asserts only after key-up — asserts expanded before, collapsed after key-down, after the repeat and after key-up.
  - `[low]` `[patch]` (blind) one test checks two behaviours and the → half depends on the ↩ half — split into two `testWidgets`, each with its own rig.
  - `[low]` `[patch]` (blind) "→ leaves the tree as it is" is weak on a collapsed tree — the → test runs on the expanded tree and checks MOBILE and MyApp stay shown.
  - `[false]` `[reject]` (blind) the `immutableSummary` group belongs in a file named after `settings_project_tab.dart` — the intent's ledger names `immutable_heads_test.dart`, and `test/` is excluded from `prefer_match_file_name`.
  - `[low]` `[patch]` (blind) the `capitalized` helper copies the production rule — expectations are literal English strings now.
  - `[low]` `[patch]` (blind) `settingsImmutableSummaryRemoteBookmarks` is never exercised — added a partial case with remote bookmarks between trunk and remote tags.
  - `[low]` `[reject]` (blind) no `\u` case through a `"""` string — both string kinds call the same `_unescape`, already covered for `"""` by the existing multi-line test.
  - `[false]` `[reject]` (blind) the menu test never exercises Redo — `GraphUndo` and `GraphRedo` share one `||` arm, and `GraphRedo` is already asserted at `app_menu_model_test.dart:573`.
  - `[low]` `[reject]` (blind) `RegExp` compiled per escape — escapes in a config value are rare; negligible cost.
  - `[false]` `[reject]` (blind) `r'"café"'` would read the same as the split literal — it would hold a literal `é`, not the `é` escape item 2 asks for; the two adjacent literals keep the escape text in the source.
  - `[low]` `[reject]` (intent) `\uZZZZ` sits in a new test, not the existing `tomlStringValue` one — it sits with the other kept-as-written escapes of item 3; same assertion either way.
  - `[false]` `[reject]` (intent) the regex also rejects whitespace inside the digits — TOML requires exactly 4 or 8 hex digits, so whitespace is invalid digits, kept as written as item 3 asks.
  - `[low]` `[reject]` (intent) surrogates not rejected — same as the edge row.
  - `[false]` `[reject]` (intent) item 4 checks `actionName`, not the menu text — the ledger names `actionName`, and the Edit menu builds "Undo …"/"Redo …" from it (asserted by the existing `Undo names the own operation` widget test).
  - `[low]` `[patch]` (intent) the two item 5 cases are one test — same as the split row.
  - `[low]` `[patch]` (intent) the held-↩ test never asserts WORK starts expanded and not which event toggled — same root cause and fix as the per-event row.
  - `[false]` `[reject]` (intent) item 1 calls the function, not the rendered row hint — the ledger asks for an `immutableSummary` group; the hint text is that function's output.
  - `[false]` `[reject]` (intent) no `## Auto Run Result`, commit or recorded outcomes — written at Finalize.

## Verification

**Commands** (story-loop gate rule: no `cargo make test` / `test-full` / `coverage`):
- `cargo make --allow-private test-flutter test/features/settings/immutable_heads_test.dart test/app/menu/app_menu_model_test.dart test/features/projects/projects_window_test.dart` -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: no new finding.
- `dart format --set-exit-if-changed app` -- expected: no change.

## Auto Run Result

Status: done (2026-11-30, one review pass, six patch entries).

**Items.**
1. Fixed (c7ac7ecaff06e82ff71e8315fbc85e25624e734f). Verified real: nothing in `app/test` called `immutableSummary`. A new group in `immutable_heads_test.dart` covers all four built-ins (jj's default, not capitalized, also before a bookmark), partial sets in jj's order (each of the four summary names appears), none (a blank custom revset included) and a bookmark first (kept as written) against a label first (capitalized), with literal English expectations.
2. Fixed (c7ac7ecaff06e82ff71e8315fbc85e25624e734f). Verified real: no test fed `tomlStringValue` a `\u`/`\U` escape. The basic-strings test now reads `"café"` as `café`, `\U0001F600` as 😀 and `\U0010FFFF` as U+10FFFF; `\uZZZZ` sits with item 3's kept-as-written escapes. The `café` input is two adjacent raw literals so the source keeps the escape text.
3. Fixed (c7ac7ecaff06e82ff71e8315fbc85e25624e734f). Verified real: `int.tryParse(..., radix: 16)` accepted a sign and `writeCharCode` threw on a negative or above-U+10FFFF code. `_writeUnicodeEscape` now takes exactly 4 or 8 hex digits (prefix regex) and a value ≤ 0x10FFFF; anything else keeps the escape as written and consumes nothing. A new test checks `\uZZZZ`, `\u-001`, `\u+0041`, `\UFFFFFFFF`, `\U00110000`, `\U-0000041` and a short `\u00`; it fails with a `RangeError` on the old code.
4. Fixed (c7ac7ecaff06e82ff71e8315fbc85e25624e734f). Verified real: no test matched the four labels. One test asserts `Create Bookmark a, b`, `Delete Bookmark a`, `Move Bookmark a` (through `GraphUndo`) and `Rename Bookmark old`.
5. Fixed (c7ac7ecaff06e82ff71e8315fbc85e25624e734f). Verified real: no test sent a `KeyRepeatEvent` to the tree or → on a project. Two tests after the "← collapses" test: a held ↩ on WORK collapses it on key down and the repeat and key up leave it collapsed; → on project `top` keeps the focus and the tree (MOBILE, MyApp shown).

**Summary.** One production change, `_writeUnicodeEscape` in `immutable_heads.dart` (item 3); the rest is tests. No `// ignore` or `exclude` added; no existing assertion changed.

**Files changed.**
- `app/lib/src/features/settings/immutable_heads.dart` — `_writeUnicodeEscape` takes exactly 4/8 hex digits up to U+10FFFF, else keeps the escape.
- `app/test/features/settings/immutable_heads_test.dart` — unicode escape cases, the kept-as-written test, the `immutableSummary` group.
- `app/test/app/menu/app_menu_model_test.dart` — the bookmark create/delete/move/rename label test.
- `app/test/features/projects/projects_window_test.dart` — the held-↩ and → on a project tests.

**Review breakdown.** 21 findings: 14 low, 7 false. Patched: 6 entries, all low (the U+10FFFF boundary; literal summary expectations instead of a helper copying the production rule; a remote-bookmarks summary case; the item 5 test split in two; the held-↩ per-event checks; the → check on the expanded tree). Deferred: none, so `deferred-work.md` gets no new entry. Rejected with reasons in the triage log: low — surrogate escapes ×3 (pre-existing, no throw, jj's parser refuses such a config first), multi-line `\u` (same `_unescape`), the per-call `RegExp`, `\uZZZZ` placement; false — the summary test's file, Redo coverage, the `café` literal, whitespace in the digits, `actionName` vs menu text, the rendered hint, the missing result section. Patched counts by verdict: high 0, medium 0, low 6. Follow-up review recommendation: false.

**Verification** (targeted, per the loop's gate rule; no full gate):
- `cargo make --allow-private test-flutter test/features/settings/immutable_heads_test.dart test/app/menu/app_menu_model_test.dart test/features/projects/projects_window_test.dart`: 137 passed (baseline 128 + 9).
- `dart format --set-exit-if-changed .` in `app`: 0 changed.
- `cargo make --allow-private test-dart-analyze`: 48 findings, the same total as on the untouched tree; the new code adds none. The only finding in a touched file is the pre-existing `setUp` at `app_menu_model_test.dart:1205` (`avoid_long_functions`, 54 lines), which Story 13.11 owns.
- Mutation check: the new escape test fails with `RangeError` against the old `_writeUnicodeEscape`.

**Residual risks.** A surrogate `\u` escape (U+D800–U+DFFF) still writes a lone surrogate without throwing, as before (rejected in the triage log).
