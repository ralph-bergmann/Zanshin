---
title: 'Story 12.2 — Repeated calls in a variable: prefer-moving-to-variable'
type: 'chore'
created: '2026-11-20'
status: 'done'
baseline_revision: 'f9519c725329c3243bc2b5ed32db0339d294e406'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-12-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      275 ignores on repeated actions (pumpAndSettle 184, sendKeyEvent family 91): the accepted reason stretched from a re-read value to a repeated action.
    evidence: |-
      DCM flags repeated non-void calls also as awaited statements (Future<int>, Future<bool>); a variable would be unused.
      Proposal: accept, or one Future<void> WidgetTester helper per package. Mirrored to deferred-work.md "Surfaced in Story 12.2".
    location: >-
      most widget tests in app/test and packages/zanshin_ui/test (git grep 'settles again after a state change')
    severity: medium
    resolved: >-
      2026-11-21 — fixed (spec-12-9-file-structure-dcm-in-gate, commit c1cb68a7): the rule is off in test folders and the 287 repeated-action ignores are gone.
  - summary: >-
      177 more reasoned ignores for awaited re-reads and calls that must run again (random draws, rebuilds, undo/push re-runs).
    evidence: |-
      DCM flags `final x = await call();`, `call()!` initializers and inner chains, so per-state locals do not clear them.
    location: >-
      e.g. app/test/features/graph/graph_ports_test.dart, graph_anchor_test.dart, app/widgetbook/graph/synthetic_layout.dart
    severity: low
    resolved: >-
      2026-11-21 — fixed (spec-12-9-file-structure-dcm-in-gate, commit c1cb68a7): the 174 test-file ignores went with the rule's exclusion for tests; the six in app/widgetbook/graph/synthetic_layout.dart stay with their reasons.
  - summary: >-
      Tests that rely on a repeated call, left unchanged with ignores.
    evidence: |-
      immutable_reasons_test.dart:57-65, graph_edges_test.dart:643-653, graph_peek_test.dart:87/98, graph_gaps_test.dart:690/697,
      graph_transition_test.dart:220/226, recorded_graph_layout_test.dart:82, graph_search_index_test.dart:95/97,
      repo_graph_source_test.dart:211/221 (app/test/features/graph); project_window_title_test.dart:49/53; shell_layout_test.dart:134/136.
    location: app/test/features
    severity: low
---

<intent-contract>

## Intent

**Problem:** DCM's `prefer-moving-to-variable` reports 3,501 findings in 176 files of the six Flutter packages (`app`, `packages/zanshin_ui`, `zanshin_settings`, `zanshin_shell`, `zanshin_shell_macos`, `zanshin_shell_platform_interface`); 2,648 are in `app/test/features`, 488 in `packages/zanshin_ui/test`. In tests, a repeated call after a `pump`, an `await` or a state change reads a new value, so a blind extraction can change what a test checks.

**Approach:** Move each repeated call into a local variable, file by file. A call that must re-read after a state change gets its own variable named for that state (`rectBefore` / `rectAfter`). Where neither works, a reasoned `// ignore:`. A test that passes only because a call repeats is left unchanged (ignore comment only) and reported to Ralph.

## Boundaries & Constraints

**Always:** No change of behaviour: nothing a user sees and nothing a test asserts changes; every test checks the same thing as before. Same test count per package. Every ignore names the rule and gives its reason in the same comment: `// ignore: prefer-moving-to-variable, <reason>` (accepted reason here: the value is re-read after a state change on purpose, and separate variables do not fit, e.g. inside a loop or a helper called twice). Every site left for Ralph (scope item 3) is listed in the spec's `deferred:` and in `_bmad-output/implementation-artifacts/deferred-work.md` under `## Surfaced in Story 12.2 (bmad-build-auto, 2026-11-20)` with its file:line. Analyze one package at a time with `dart analyze`. Absolute paths; never a bare `cd`.

**Never:** Touch other rules' findings (`prefer-match-file-name`, `prefer-extracting-callbacks`, `always-remove-listener`, the plugin rules) beyond what an edit needs to stay clean; no new finding of any rule. Change `linter/flutter.yaml` or the rule's options (Ralph's DCM plan ignores options anyway). Rename files or symbols. Run the full gate (`cargo make test` / `test-full` / `coverage`) — the story loop runs it once at its end. Touch `packages/zanshin_core` (not in scope).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Lazy value | the same `Finder` (`find.*`, a file-local finder helper, `.first`/`.last` of a finder) twice | one `final Finder x = …;` reused — a finder re-evaluates on each use | none |
| Plain repeat | the same read twice with no `pump`, `await`, tap, `setState`, notifier write or other mutation between | one local reused | none |
| Re-read after a change | `tester.getRect(f)` / `tester.widget(…)` / `model.value` read, then `await tester.pump()` (or a mutation), then read again | each read is the whole initializer of its own `final` local named for its state (`rectBefore`, `rectAfter`); DCM does not flag a call that is a variable's whole initializer | if separate locals do not fit, keep the calls with a reasoned ignore on every flagged occurrence |
| Test relies on the repeat | caching would change what the test checks, or the test only passes because of the re-read | code unchanged; reasoned ignore on each flagged occurrence; listed in deferred for Ralph | none |
| Library code | `widget.model…`, `context.l10n…`, `row.bookmark…` repeated in one function | one local at the top of the function or block; in an `async` method, a `widget`/state read after an `await` stays a fresh read | none |

</intent-contract>

## Code Map

- DCM behaviour, measured on `f9519c72` with a scratch test file (deleted): DCM flags **every** occurrence of a repeated chain in one function body, the first one included (3,501 = all occurrences). `await` does not reset it. A call that is the **whole** initializer of a variable (`final Rect r = tester.getRect(f);`) is not counted; a chain in an initializer (`final double w = tester.getSize(f).width;`) is. A closure is its own block. `// ignore: prefer-moving-to-variable, <reason>` on the line above, or at the end of the line, suppresses only that line's occurrence and satisfies `prefer-commenting-analyzer-ignores`.
- Findings per file: run the DCM command in Verification and read the `at <file>:<line>:<col>` lines under each `prefer-moving-to-variable` entry. Largest files: `app/test/features/graph/graph_inspector_test.dart` 309, `app/test/features/projects/projects_window_test.dart` 149, `app/test/features/graph/inspector_diff_test.dart` 141, `app/test/features/shell/floating_shell_test.dart` 136, `app/test/features/graph/graph_view_test.dart` 134, `graph_ports_test.dart` 94, `graph_view_model_test.dart` 89, `graph_stacks_test.dart` 83, `graph_card_test.dart` 78; `packages/zanshin_ui/test/controls/zs_menu_test.dart` 51.
- Split by area: `app/test/features` 2,648; `packages/zanshin_ui/test` 488; `app/test/app` 137; `app/lib/src` 127; `app/test/widgetbook` 30; `packages/zanshin_settings/test` 25; `app/widgetbook` 24; `packages/zanshin_ui/lib` 12; `app/tool/gen_grain_tile.dart` 2; `packages/zanshin_shell/test` 2; `app/test/{l10n,helpers,architecture}` 6.
- Typical sites: `app/test/features/graph/graph_inspector_test.dart:873-874` (`tester.widget<ZsButton>(_button('inspector-edit'))` twice, no pump between → one local); `:741`/`:753` (`find.byKey(…'inspector-commit-id')` twice across pumps → one `Finder`, finders are lazy); `app/lib/src/features/bookmarks/bookmark_list_view.dart:574-627` (`widget.model`, `row.bookmark` → locals); `app/lib/src/app/menu/app_menu.dart:384`/`:646` (`_run(_actions.openProjects)` in one build).
- Test counts before (Story 12.1, same tree): `cargo make test-app` 2,678 tests; `packages/zanshin_ui` 488. Capture `zanshin_settings`, `zanshin_shell`, `zanshin_shell_macos`, `zanshin_shell_platform_interface` counts before editing.

## Tasks & Acceptance

**Execution:**
- Before editing -- run the DCM command and the tests of every package with findings; save the finding list and the test counts -- the baseline for "no rise" and "same count".
- Every file with a `prefer-moving-to-variable` finding (176 files; list from DCM) -- apply the matrix row that fits each site; a site that matches the "test relies on the repeat" row gets only ignore comments and a deferred entry -- the story's scope items 1–3.
- `_bmad-output/implementation-artifacts/deferred-work.md` and this spec's `deferred:` -- one entry per item 3 site or other question for Ralph, shape: `- **<summary>.** <High|Medium|Low>.` / `  - <evidence, file:line>` / `  - **Follow-up:** <…>` -- the run's mirroring rule.

**Acceptance Criteria:**
- Given the six packages, when the DCM command runs, then it reports no `prefer-moving-to-variable` and no rule's count rises (before: `prefer-match-file-name` 161, `prefer-extracting-callbacks` 85, `always-remove-listener` 13).
- Given each package with a change, when its tests run, then they are green with the same test count as before.
- Given each package with a change, when `dart analyze` runs in it alone, then it reports no finding that was not there before, and `dart format --set-exit-if-changed` changes nothing.
- Given every new `// ignore: prefer-moving-to-variable`, when read, then its comment gives the reason.

## Spec Change Log

## Review Triage Log

### 2026-11-20 — Review pass
- verdicts: 19 findings — high 0, medium 1, low 14, false 4, maybe-false 0 (edge-case and verification-gap layers: none)
- findings:
  - `[false]` `[reject]` (blind) sprint-status still `backlog`, witness numbers not in the diff — both are finalize steps: sprint-status set to `done` and the numbers recorded under Auto Run Result.
  - `[low]` `[patch]` (blind) deferred-work says "about 160" ignores and its `git grep` also lists the pump/key ignores — count corrected to 177, the grep now excludes the pump/key reasons (deferred-work.md and frontmatter).
  - `[low]` `[patch]` (blind) the item-3 entry mixes "accidental pass" with "repeat is the point" and its follow-up contradicts itself — added that no accidental passer was found, follow-up is "none".
  - `[low]` `[reject]` (blind) "settles again …" sits on the first occurrence too — noted in the Ralph question; rewording ~275 lines is moot until Ralph picks ignore or helper.
  - `[low]` `[patch]` (blind) `graph_anchor_test.dart`: ignores where per-state locals fit (flyout test, `PerNodeTops`) — the four ignores replaced by `maxX/YWithoutFlyout`/`WithFlyout`, `maxXBefore`/`maxXAfter`/`maxYAfter`, each read at the same moment.
  - `[low]` `[reject]` (blind) neighbouring identical reads left inline — DCM does not flag them; hoisting beyond the rule is no part of the story.
  - `[low]` `[reject]` (blind) 91 matchers hoisted into locals — DCM flags repeated matcher calls; the rule is the story, and a matcher local reads the same.
  - `[low]` `[patch]` (blind) two tests clear an awaited re-read with an un-awaited `Future` local, others use ignores — the call still runs at the same point; the workaround is now named in deferred-work for Ralph.
  - `[low]` `[patch]` (blind) `graph_card_render.dart` built the regular subject style on every card layout — now `static final _subjectRegular`.
  - `[low]` `[reject]` (blind) `push_sheet.dart` gains a local `remoteChip` function — a closure, not a method: per-package plugin findings unchanged (app 667); Story 12.3 reworks this file.
  - `[false]` `[reject]` (blind) explicit local types dropped in `graph_search_field`, `revset_configs_window`, `push_sheet` — restoring them trips the active `omit_obvious_local_variable_types` lint (implementer checked).
  - `[low]` `[patch]` (blind) `zs_popover.dart` local `meta` reads like `ZsType.meta` — renamed `sansMd`.
  - `[low]` `[reject]` (blind) `g[s]!` kept in the new `if-case` in `graph_search_index.dart` — keeps the old throw on a missing scope; `rows?` would silently skip it, a behaviour change.
  - `[low]` `[reject]` (blind) two ignores for one situation worded differently (`repo_graph_source_test.dart:211/221`) — cosmetic, both name the reason.
  - `[medium]` `[defer]` (intent) 453 ignores, none with one of the epic's four accepted reasons; Ralph asked for ignores "only in exceptional cases" — the epic routes other reasons to Ralph with a proposal; deferred (frontmatter items 1–2, deferred-work "Surfaced in Story 12.2") with the helper alternative. Ralph's choice decides whether the 275 pump/key ignores become a helper.
  - `[false]` `[reject]` (intent) the spec records no check outcomes — recorded under Auto Run Result at finalize.
  - `[low]` `[patch]` (intent) deferred-work uses `**Proposal:**` instead of `**Follow-up:**`; the item-3 sites are one entry — label fixed; the one entry lists every site with file:line, as the spec's `deferred:` does.
  - `[low]` `[reject]` (intent) no Marionette check of the touched windows — the `lib` edits are local hoists with the same values; 2,678 app tests incl. `catalogue_smoke_test.dart` pass; named under residual risks.
  - `[false]` `[reject]` (intent) item 3 "leaves it as it is" vs the zero-finding witness — the spec's matrix settles it: code unchanged, ignore comment only.

## Design Notes

The volume (3,501 sites) suits parallel workers, each owning a disjoint set of files (e.g. `graph_inspector_test.dart` alone; the other `app/test/features/graph` files; `app/test/features/{projects,shell}`; the rest of `app/test`; `packages/zanshin_ui`; `app/lib` + `app/widgetbook` + `app/tool` + the small packages). A worker edits with Edit only, checks its own files with the DCM command restricted to them, and does not run `flutter test` (parallel runs in one package share build state); the lead runs the package tests once all workers are done and bisects a failure by file with `cargo make test-app <file>`.

Before/after shape:

```dart
final Rect rectBefore = tester.getRect(card);
await tester.drag(card, const Offset(40, 0));
await tester.pump();
final Rect rectAfter = tester.getRect(card);
expect(rectAfter.left, rectBefore.left + 40);
```

## Verification

**Commands** (`R=/Users/ralph.bergmann/development/projects/privat/Zanshin`; absolute paths, no `cd`):
- `dcm analyze --root-folder=$R $R/app $R/packages/zanshin_ui $R/packages/zanshin_settings $R/packages/zanshin_shell $R/packages/zanshin_shell_macos $R/packages/zanshin_shell_platform_interface` -- count rules with `grep -oE '^ +[a-z]+(-[a-z]+)+ :' | sort | uniq -c`; expected: no `prefer-moving-to-variable`, other counts not higher. Console reporter only (no JSON on Ralph's license). For a subset, pass the files instead of the package folders.
- `dart analyze $R/<package>` per touched package, one at a time -- expected: no finding that was not there before (plugin findings before: app 667, zanshin_ui 173, zanshin_shell 1, others 0).
- `cargo make test-app` (app; pinned jj/git environment — a plain `flutter test` in `app` fails 7 tests on unpinned config) and `flutter test` (Dart MCP `run_tests`) in each other touched package -- expected: green, test count equal to the baseline.
- `dart format --output=none --set-exit-if-changed $R/<package>` per touched package -- expected: exit 0.

## Auto Run Result

Status: done. Blocking condition: none.

**Summary.** DCM's `prefer-moving-to-variable` went from 3,501 findings to 0 in the six Flutter packages. Eight parallel workers, each owning its own files, hoisted repeated calls into locals: finders and matchers into one local each (finders are lazy), plain repeats into one local, re-reads after a pump, await or action into one `final` local per state (`rectAfterDrag`, `maxXWithFlyout`, …). `lib` code got small local hoists. Where a local does not fit, the call keeps a reasoned `// ignore: prefer-moving-to-variable, <reason>`: 449 lines, of them 184 on `pumpAndSettle` and 91 on the `sendKeyEvent` family (DCM flags a repeated non-void action even as an awaited statement). These go to Ralph as a question with a helper proposal.

**Files changed.**
- 140-odd test files in `app/test`, `packages/zanshin_ui/test`, `packages/zanshin_settings/test`, `packages/zanshin_shell/test`: locals, per-state locals, reasoned ignores.
- 29 `app/lib` files, 6 `packages/zanshin_ui/lib` controls, 4 `app/widgetbook` files, `app/tool/gen_grain_tile.dart`: local hoists (e.g. `graph_card_render.dart` gets a `static final _subjectRegular`; `app_menu.dart` shares one Open Projects callback; `graph_inspector.dart` / `operation_changes.dart` read `settings.value.general` once per listener call).
- `_bmad-output/implementation-artifacts/deferred-work.md`: "Surfaced in Story 12.2" — the two ignore questions for Ralph and the ten tests whose repeated call is the point of the check.

**Review.** 19 findings: 9 patched (all low: deferred-work wording ×4 rows, `graph_anchor_test` per-state locals, `_subjectRegular`, `sansMd` rename, Future-local workaround documented), 1 deferred (medium: the 449 ignores, Ralph's call), 9 rejected (4 false, 5 low not worth it; reasons in the Review Triage Log). Patched counts by verdict: high 0, medium 0, low 9. Follow-up review recommended: false.

**Verification (targeted checks; full gate not run per the loop's gate rule).**
- `dcm analyze` over the six packages: `prefer-moving-to-variable` 3,501 → 0; `prefer-match-file-name` 161, `prefer-extracting-callbacks` 85, `always-remove-listener` 13 (unchanged); no `prefer-commenting-analyzer-ignores`.
- `dart analyze`, one package at a time: app 667, zanshin_ui 173, zanshin_shell 1, zanshin_settings 0 — the same findings as before (implementer compared per file and rule).
- `dart format --output=none --set-exit-if-changed`: exit 0 for app, zanshin_ui, zanshin_settings, zanshin_shell.
- `cargo make test-app`: 2,678 passed (2,678 before). `flutter test`: zanshin_ui 488 (488 before), zanshin_settings 64, zanshin_shell 26 (counts taken before editing). Re-run after the review patches: app 2,678 and zanshin_ui 488 green. `zanshin_shell_macos` and `zanshin_shell_platform_interface` had no finding and no change.

**Residual risks.** No Marionette check of the windows whose `lib` code got hoists (projects window, revset configs window, push sheet, settings groups): the values are the same and the catalogue smoke tests pass, but nothing was looked at. `settings_widgets.dart` now reads `ZsMetrics.of(context)` for a group without a well too (one more inherited dependency). The ignore volume waits on Ralph's answer.
