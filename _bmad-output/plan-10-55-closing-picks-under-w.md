---
title: 'Closing run of Story 10.55: a real-split witness for the tied part, side-by-side orphan pairing, gen-l10n comments'
type: bugfix
ticket: ''
created: '2026-12-01'
status: built
baseline_revision: '0ac67644eca127d361b04e3f7c56b9d18195b2f7'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
warnings: [oversized]
deferred:
  - summary: >-
      packages/zanshin_ui's generated zs_localizations.dart and its l10n.yaml still follow the old gen-l10n output; the current toolchain regenerates the file to the material_ui shape on `flutter pub get`.
    evidence: |-
      packages/zanshin_ui/lib/l10n/zs_localizations.dart:6 imports flutter_localizations and lists GlobalMaterialLocalizations.delegate / GlobalCupertinoLocalizations.delegate / GlobalWidgetsLocalizations.delegate; `flutter pub get` (Flutter 3.51.0-1.0.pre-456) rewrote it to `material_ui ... show GlobalMaterialLocalizations` and `...GlobalMaterialLocalizations.delegates` (restored in this run, outside its three items). packages/zanshin_ui/l10n.yaml:7-9 and pubspec.yaml:14 carry the same stale comments the app had.
    location: >-
      packages/zanshin_ui/lib/l10n/zs_localizations.dart:6, packages/zanshin_ui/l10n.yaml:7-9, packages/zanshin_ui/pubspec.yaml:14
    severity: low
---

<intent-contract>

## Intent

**Problem:** Story 10.55 left three items. (1) "Picking the tied part under `-w` and splitting gives the same file as picking its sections in the exact view" is only checked on the composer's selection, never against a real split. (2) Side by side, a removed orphan row (exact context that `-w` shows as removed; `_orphansJoined` gives it the part above) paired with an added line of another part makes the row take the orphan's part, so the added line's part loses its strip on that row and its checkbox moves down. Verified in real jj 0.47.1 output: old `a c ooo pp` → new `A c mmm "  pp" ooo` gives at `-w` `~a/A`, ` c`, `-ooo`, `+mmm`, ` pp` (whitespace-only pair), `+ooo`; `-ooo` (exact context) sits right before `+mmm` (exact section tied with `-pp` through the `pp` pair), and the part above `-ooo` is `a→A`'s. (3) Three comments describe the old `flutter gen-l10n` output; the `deprecated_member_use` header and the `flutter_localizations` dependency are no longer needed (verified: without them the toolchain regenerates cleanly, `dart analyze lib/l10n` is clean, and `pubspec.lock` does not change).

**Approach:** (1) A real-repo test that splits once with the tied part picked at `-w` and once with its sections picked from the exact read, and compares both resulting files. (2) Side by side, a row whose one cell is a joined orphan takes the other cell's part; a real-repo check that jj produces the pairing, and a side-by-side widget witness seen red first. (3) Drop the header and the dependency, reword the comments (done during planning; see Implementation Notes).

## Boundaries & Constraints

**Always:** Witness rule: every behaviour change gets a test seen failing without it (TDD). Real-worker tests use non-default diff options (`-w`) and assert on jj's real output. Keep the unified layout as it is (each line its own row, the orphan keeps the part above). Plain Language in comments; no story numbers in new comments.

**Never:** Change Rust, jj's `-w` alignment, `_orphansJoined`'s rule for unified rows, or `exactRows`. Touch `packages/zanshin_ui` (its own generated `zs_localizations.dart` drifts the same way; that is a new deferred finding, not this run's work). Run `cargo make test` / `test-full` / `coverage`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Orphan left, own part right | side by side, `-ooo` (joined p0) paired with `+mmm` (p1) | row has p1: p1's strip, p1's checkbox on this row | none |
| Orphan right, own part left | an added orphan paired with a removed line of its own part | row has the removed line's part (left wins as before) | none |
| Both cells orphans, or one cell empty | joined orphan alone or with another orphan | row has the left cell's part, else the right's (as before) | none |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/inspector_diff_view.dart` -- `DiffLineRow` (638): add `final bool joined` (default false), set to true only by `_orphansJoined` (889) for the rows it fills in; doc it.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_partsByNumber` (1121) maps numbers to parts; `_SideBySideRowList.flush` (1157), line 1173 `_partOf(left) ?? _partOf(right)`; `_partOf` (1232). Make the part lookup able to tell a joined cell, and prefer the non-joined cell's part. Simplest: map numbers to the `DiffLineRow` instead of its part.
- `app/test/features/graph/inspector_diff_view_test.dart` -- group `Story 10.33 / 10.41: whitespace ignored`: helpers `ignoring`, `sectioned`, `exactFile`, `shape`, `wsView(exact:, ignoring:, picked:, layout:)` (2068), `_rowOf(text, layout)` (3482), `_stripOf` (3490). Line spec format `_line('~   1    1|[-a-]{+A+}')`; a whitespace-only pair is `'    4    4|{+  +}pp'` in `whitespaceLines`. Story 10.55 layout tests at 2259 show the pattern.
- `app/test/features/graph/graph_actions_test.dart` -- real worker. `rewriteRepo(name, before, after)` (~600), `shown(repo, commitId, DiffWhitespace.ignoreAllSpace)` returns exact, ignoring, blocks, rows; `GraphSplit(at, message:, hunks: HunkChoice(left: entry.parentTreeIds, files: [FileSelection.hunks('x.txt', keys)]))` run through `model.run` (see the split test at ~890: `born.single` is the rest); `repo.handle.fileShow(paths:, revision:)` reads a file.
- `app/l10n.yaml`, `app/pubspec.yaml`, `app/lib/src/l10n/strings.dart`, `app/lib/l10n/app_localizations*.dart` -- item 3, already edited.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/graph/graph_actions_test.dart` -- add one real-repo test with old `a\nc\nooo\npp\n` → new `A\nc\nmmm\n  pp\nooo\n`: (a) at `-w` `blocks.single.parts` is `[[S0], [S1, S2]]` from `exact.sections`, and the rows hold `removed 3` with the part of `changed 1 1` directly followed by `added 3` with the tied part (the pairing item 2 fixes occurs in jj's output); (b) split it in two repos, one with `blocks.single.parts[1]` (the tied part at `-w`), one with `exact.sections[1]` and `exact.sections[2]` as picked in the exact view; both splits leave identical `x.txt` on the split change and on the rest -- item 1 and item 2's real-output check.
- [x] `app/test/features/graph/inspector_diff_view_test.dart` -- a fixture of that same file (exact read and `-w` read, sections as the real test reads them) and a side-by-side widget test: with the tied part picked, the `ooo | mmm` row shows the picked strip and holds the tied part's checkbox; the `a | A` row shows the unpicked strip. Add a `diffBlockRows` shape assertion of the fixture. Run it red before the fix.
- [x] `app/lib/src/features/graph/inspector_diff_view.dart`, `app/lib/src/features/graph/inspector_diff_hunk.dart` -- the `joined` flag and the side-by-side preference -- makes the witness green.

**Acceptance Criteria:**
- Given the file above at `-w` side by side with the tied part picked, when it renders, then the row pairing `ooo` with `mmm` carries the tied part's picked strip and checkbox, and two part checkboxes show in all.
- Given the same change split with the tied part at `-w` and with its two sections in the exact view, when both splits finish, then both repos hold the same `x.txt` on the split change and on the rest.

## Implementation Notes

- Item 3 was done during planning, to verify it: `app/l10n.yaml` lost the `deprecated_member_use` header and its comment; `flutter gen-l10n` (Flutter 3.51.0-1.0.pre-456, master) then drops the header from `app/lib/l10n/app_localizations.dart` and `app_localizations_en.dart`; `dart analyze lib/l10n` is clean. `flutter_localizations` left `app/pubspec.yaml` (no app code imports it; `material_ui` depends on it, so `intl: any` keeps its pin and `pubspec.lock` is unchanged); the comment moved to `intl`. `strings.dart` 14-16 reworded. `flutter pub get` also regenerated `packages/zanshin_ui/lib/l10n/zs_localizations.dart` to the new shape; that file was restored (out of scope).

## Plan Change Log

- 2026-12-01 (build): the planned file `a c ooo pp` → `A c mmm "  pp" ooo` does not produce the pairing under the gate's pinned (default) jj config: with one word a line, jj inlines old 3 and new 3 as one changed line `[-ooo-]{+mmm+}` (`diff.color-words.max-inline-alternation` 3), which already carries the tied part. The tests use four words a line instead, `o1 o2 o3 o4` and `m1 m2 m3 m4`: jj then prints `-   3` and `+   3` as separate lines, exactly the planned shape. Seen with the real worker and with `jj 0.47.1 diff -w --color-words` at `JJ_CONFIG=/dev/null`. The `+   5` row (the o line's new side) is joined too, so the shape test expects `joined` on old 3 and new 5.

## Review Triage Log

### 2026-12-01 — Review pass
- verdicts: 17 findings — high 0, medium 1, low 9, false 7, maybe-false 0
- findings:
  - `[false]` `[reject]` (blind) The l10n cleanup is unrelated to the story and should be its own commit — item 3 of the intent asks for it; it gets its own commit message section and a row under Auto Run Result.
  - `[low]` `[defer]` (blind) `packages/zanshin_ui` still on the old gen-l10n shape (flutter_localizations import, `deprecated_member_use` header) — outside the three items; the current toolchain regenerates `zs_localizations.dart` to the material_ui shape on `flutter pub get`. Deferred and mirrored to the ledger.
  - `[low]` `[patch]` (blind) `strings.dart:44-45` still says "flutter's `GlobalMaterialLocalizations`" — now "a `GlobalMaterialLocalizations`".
  - `[low]` `[patch]` (blind) `_orphansJoined` sets `joined` on a row it leaves without a part, against the field's doc — `joined: above != null`.
  - `[low]` `[patch]` (blind) The owner expression is hard to read — rewritten as `r != null && !r.joined && (l == null || l.joined) ? r : l ?? r`.
  - `[false]` `[reject]` (blind) The fallback to the other cell's part is gone — `_rowsByNumber` maps only rows with a part, so an owner row always has one; a cell without a part reads as absent and the other cell owns the row.
  - `[low]` `[patch]` (blind) The two-joined-cells test does not check where the checkboxes go — added: none on the x row, one on the Q row, two in all.
  - `[false]` `[reject]` (blind) A lone joined left cell is untested — the Story 10.55 parse_test layout test covers it (old 171–173 and 190, joined, unpaired, must carry the picked strip); a missing left with a joined right is the new "joined cell alone" test.
  - `[medium]` `[patch]` (blind) The hand-built `_tiedIgnoring` fixture is not pinned to the real read — the real-worker test now asserts the full row list with parts and `joined` flags, the shape the fixture stands in for.
  - `[low]` `[patch]` (blind) The real-worker test never asserts part 0 for the changed row — covered by the full row list above.
  - `[low]` `[reject]` (blind) The "joined cell alone" test finds its row by render order (`.last`) — the order is deterministic for this fixture; a sturdier finder adds code for no failure seen.
  - `[low]` `[patch]` (edge) The real-worker test depends on jj's default context and `max-inline-alternation` — `skip: unpinnedJjConfigSkip`, as the 10.41 text_field test.
  - `[low]` `[reject]` (edge) `indexWhere` of -1 would throw a RangeError — gone with the full row-list assertion.
  - `[false]` `[reject]` (intent) Item 1 hands the part's keys to `GraphSplit` instead of a UI pick — the ledger follow-up asks for exactly this real-repo test; the pick-to-keys step is covered by `graph_inspector_test.dart`.
  - `[false]` `[reject]` (intent) The side-by-side rule is broader than the evidence (right-side orphans) — the intent says "prefer the non-orphan cell's part for the row", which is side-independent; the I/O matrix pins the other cases.
  - `[false]` `[reject]` (intent) Item 3 removes the header and the dependency instead of only checking — the run's rule is "fix it if it is real"; both were shown unneeded (clean regeneration, 0 analyzer findings, unchanged `pubspec.lock`).
  - `[false]` `[reject]` (intent) No Auto Run Result, witnesses or ledger mirror in the diff — written at finalize, below.

## Design Notes

A joined cell yields to the cell it pairs with, so a part's own line decides the row:

```dart
final DiffLineRow? l = _rowOf(left), r = _rowOf(right);
// A joined cell yields to a cell of its own part.
final DiffLineRow? owner = r != null && !r.joined && (l == null || l.joined) ? r : l ?? r;
final int? part = ... owner?.part;
```

`_rowOf` looks a line up by its left number, else its right (as `_partOf` does today, so a whitespace pair still finds its row). The rule is the I/O matrix.

## Verification

**Commands:**
- `cargo make test-app test/features/graph/inspector_diff_view_test.dart` (from the repo root) -- expected: all pass; the new widget test was seen failing before the fix.
- `cargo make test-app test/features/graph/graph_actions_test.dart` -- expected: all pass.
- `cargo make test-app test/features/graph/graph_inspector_test.dart` -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: no findings.
- `dart format --set-exit-if-changed app/lib app/test` -- expected: exit 0.

**Verification notes (2026-12-01):**
- Checks run, after the review patches: `cargo make test-app test/features/graph/inspector_diff_view_test.dart test/features/graph/graph_actions_test.dart test/features/graph/graph_inspector_test.dart` -- 419 passed, none skipped; `cargo make --allow-private test-dart-analyze` -- 0 findings; `dart format --set-exit-if-changed app/lib app/test` -- 0 changed. For item 3 during planning: `flutter gen-l10n` without the header -- clean output; `dart analyze lib/l10n` -- no issues; `flutter pub get` without `flutter_localizations` -- `pubspec.lock` unchanged. No Rust, FFI, schema or jj verb changed: no cargo, codegen or parity checks.
- Witnesses:
  - `side by side at -w with the tied part picked: the row pairing the moved o line with the tied part's m line carries the tied part's picked strip and its checkbox; a→A its own unpicked strip` (`app/test/features/graph/inspector_diff_view_test.dart`) -- red by the implementer before the fix, and red again in this run with the old rule (`l?.part ?? r?.part`) put back for one run: `Expected: Color(alpha: 1.0 …) Actual: Color(alpha: 0.0 …)` at `expect(_stripOf(tester, paired)?.pick, ZsColors.night.accentLine, reason: "the tied part's picked strip")`.
  - Not witnesses, no behaviour change: the real-worker test `under -w the tied part splits like its sections picked exactly; …` (`graph_actions_test.dart`, item 1, and jj's row shape for item 2); the three matrix tests (a joined cell alone, own left with joined right, two joined cells), whose rows keep the old outcome; the tied fixture's `diffBlockRows` shape test. Item 3 changes comments, a generated header and a dependency only.
  - The matrix tests "own left with joined right" and "two joined cells" use hand-shaped `-w` reads: jj 0.47.1 aligns the identical lines in those files and does not produce the pairing, so they pin the rule for shapes no real read was found for.

## Auto Run Result

Status: built

**Items:**
1. Fixed (f90cdbfc): a real-worker test in `app/test/features/graph/graph_actions_test.dart` splits `a c o pp` → `A c m "  pp" o` once with the tied part picked at `-w` and once with its two sections picked from the exact read; both leave the same `x.txt` on the split change and on the rest. No behaviour change.
2. Fixed (f90cdbfc): real `jj diff -w` output does pair a removed orphan with an added line of another part (the same test pins jj's rows; it needs lines of four words, since with one word jj inlines them as one changed line). Side by side a row now takes the part of its non-joined cell: `DiffLineRow.joined`, set by `_orphansJoined`, and `_SideBySideRowList.flush` picks the owner cell. Unified rows are unchanged.
3. Fixed (f90cdbfc): the `deprecated_member_use` header (in `app/l10n.yaml` and both generated files) and the `flutter_localizations` dependency of `app` are no longer needed with the `material_ui` output and are gone; the comments in `strings.dart` (two) and `pubspec.yaml` describe the current output. `packages/zanshin_ui` has the same drift: deferred (low), mirrored to `deferred-work.md`.

**Files changed:**
- `app/lib/src/features/graph/inspector_diff_view.dart` -- `DiffLineRow.joined`, set by `_orphansJoined`.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- side by side, rows by number and the owner cell's part.
- `app/test/features/graph/inspector_diff_view_test.dart` -- the tied fixture, its shape test, the witness and three matrix tests.
- `app/test/features/graph/graph_actions_test.dart` -- the real-worker split and row-shape test.
- `app/l10n.yaml`, `app/lib/l10n/app_localizations.dart`, `app/lib/l10n/app_localizations_en.dart`, `app/pubspec.yaml`, `app/lib/src/l10n/strings.dart` -- item 3.

**Review:** 17 findings. Patched 7 (medium 1: the real-worker test pins the full row shape the fixture stands in for; low 6: a stale comment, `joined` only with a part, the owner expression, checkbox asserts in the two-joined test, part 0 asserted, the pinned-config skip). Deferred 1 (low: `zanshin_ui`'s gen-l10n drift). Rejected 9, with reasons in the Review Triage Log: 7 false, 2 low (a row found by render order, a RangeError that the row-shape assertion removed).

**Follow-up review recommended:** false (patched: high 0, medium 1, low 6).

**Verification:** see the verification notes above.

**Residual risks:** no full quality gate ran (the story loop runs it); the change was not looked at in the running app.
