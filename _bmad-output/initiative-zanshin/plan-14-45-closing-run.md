---
title: 'Story 14.45 closing run: the push sheet section label without toUpperCase'
type: refactor
ticket: ''
created: '2026-12-06'
status: built
baseline_revision: '8d79d9f09ba819a93226f553adc5ad71f55df827'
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
      Other code still changes the case of translated text: `ZsType.caps` (`text.toUpperCase()`) on l10n strings, and the immutable-heads summary capitalizes its first letter in code.
    evidence: |-
      Pre-existing, outside this run's one item. `ZsType.caps` is applied to translated text at graph_peek.dart:259-260 (peekImmutable), projects_window.dart:1831 (identityCaption), projects_tree.dart:1861 (projectOpen), and to labels passed in at settings_group.dart:86, graph_search_field.dart:2377, zs_popover_header.dart:26 and zs_menu_panel.dart:837; the `capsLabel` doc comment tells callers to pass text through `caps`. settings_project_tab.dart:45-48 joins localized labels with ', ' and upper-cases the first character. Each breaks the rule that no code joins, upper-cases or lower-cases a translated text.
    location: >-
      packages/zanshin_ui/lib/src/design/zs_type.dart:276; app/lib/src/features/settings/settings_project_tab.dart:45
    severity: low
  - summary: >-
      The push sheet's section label is a plain Text, not marked as a heading for VoiceOver.
    evidence: |-
      Pre-existing: `_SectionHeader` in push_sheet.dart renders the label without `Semantics(header: true)`, so heading navigation skips it. Outside this run's one item.
    location: >-
      app/lib/src/features/sync/push_sheet.dart:524
    severity: low
---

<intent-contract>

## Intent

**Problem:** Story 14.45 deferred one item: the push sheet's section label upper-cases a translated string in code, `(hasTags ? strings.pushSheetBookmarksAndTags : strings.pushSheetBookmarks).toUpperCase()` in `_SectionHeader` (`app/lib/src/features/sync/push_sheet.dart:525`). Story 14.45's criterion 4 rule says no code joins, upper-cases or lower-cases a translated text. A translation cannot choose its own caps while code upper-cases it (some languages have no case, or case rules that `toUpperCase` gets wrong).

**Approach:** Do what Story 14.45 did for `revsetConfigsBuiltIn` / `revsetConfigsCustom`: the ARB values `pushSheetBookmarks` and `pushSheetBookmarksAndTags` hold the shown caps ("BOOKMARKS", "BOOKMARKS AND TAGS"), their descriptions say they are shown as written in the caps label style, `flutter gen-l10n` regenerates the localizations, and `_SectionHeader` drops `.toUpperCase()`. English reads exactly as today. A widget test pins both labels.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Change Story 14.45's code only as far as the item needs. The two ARB entries are used only at `push_sheet.dart:525`; touch nothing else in the push sheet.

</intent-contract>

## Implementation Notes

Oneshot: one deferred item, two ARB values, one `.toUpperCase()` removed, one pin test.

- Item 1 verified real: `push_sheet.dart:525` upper-cased `pushSheetBookmarks` / `pushSheetBookmarksAndTags`, and these two entries are used nowhere else.
- New pin test in `push_sheet_test.dart` (group "push without thinking about tracking", which already has a plan with a tag): it passed on the old code. With only `.toUpperCase()` removed it went red (0 widgets with text "BOOKMARKS"); with the ARB values in caps it is green again. So English output is unchanged and the test holds the caps in the ARB.
- Files: `app/lib/l10n/app_en.arb` (values in caps, descriptions say "shown as written, in the caps label style", as `revsetConfigsBuiltIn` does), regenerated `app/lib/l10n/app_localizations.dart` and `app_localizations_en.dart`, `app/lib/src/features/sync/push_sheet.dart` (`_SectionHeader`), `app/test/features/sync/push_sheet_test.dart`.

## Plan Change Log

- After review: the two ARB descriptions say "shown as written, in capitals" (the label uses `ZsType.body` at `fsSm` w600, not `ZsType.capsLabel`, so "caps label style" was wrong); the pin test is split into one test per label, each also checking that the other label is absent.

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 12 findings — high 0, medium 0, low 7, false 5, maybe-false 0 (the edge-case lens reported none)
- findings:
  - `[low]` `[patch]` (blind) The ARB descriptions say "in the caps label style", but `_SectionHeader` uses `ZsType.body` (fsSm, w600), not `ZsType.capsLabel`. — Reworded both to "shown as written, in capitals"; `flutter gen-l10n` rerun.
  - `[low]` `[defer]` (blind) `ZsType.caps` still upper-cases translated strings at graph_peek, projects_window, projects_tree, settings_group, graph_search_field. — Pre-existing; the intent limits this run to item 1. Recorded in `deferred`.
  - `[low]` `[reject]` (blind) Nothing stops `.toUpperCase()` from coming back on the caps strings. — Upper-casing an all-caps English string changes nothing a test can see; only an analyzer rule could catch it, which is new tooling beyond a one-line item.
  - `[low]` `[patch]` (blind) The test disposed the first rig while its widgets were still mounted. — Split into two `testWidgets`, one rig each.
  - `[low]` `[patch]` (blind) The tag case did not check that plain "BOOKMARKS" was gone. — Each test now expects the other label `findsNothing`.
  - `[false]` `[reject]` (blind) The plan has no Witnesses list or recorded outcomes. — Written at Finalize, as the workflow orders; see Verification below.
  - `[low]` `[defer]` (blind) The section label is not marked as a heading for VoiceOver. — Pre-existing, outside item 1. Recorded in `deferred`.
  - `[false]` `[reject]` (verification-gap, other) The new test passes on the old code, so it cannot be a witness. — Agreed and never claimed: the run changes no behaviour, and Verification says so in one line. Names no code defect.
  - `[low]` `[defer]` (verification-gap, other) `settings_project_tab.dart:45-48` joins localized labels and capitalizes the first letter in code. — Pre-existing, outside item 1. Recorded in `deferred` with the `ZsType.caps` sites (same rule).
  - `[false]` `[reject]` (intent-alignment) The test cannot tell caps in the ARB from `toUpperCase()` in code. — Same as the rejected reintroduction finding: in English the two are indistinguishable by design ("English must read exactly as today"); the test pins the English text, and the red run with only `.toUpperCase()` removed shows it holds the caps.
  - `[false]` `[reject]` (intent-alignment) The plan lacks the Witnesses line. — Written at Finalize.
  - `[false]` `[reject]` (intent-alignment) No `## Auto Run Result` and no commit hash yet. — Written at Finalize, after the commit.
## Verification

**Commands:**
- `cd app && flutter gen-l10n` -- expected: regenerates `app/lib/l10n/app_localizations*.dart`
- `cd app && flutter test test/features/sync/push_sheet_test.dart` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings
- `cd app && dart format --set-exit-if-changed lib test` -- expected: 0 changed

**Checks run (2026-12-06):**
- `flutter gen-l10n` in `app/` after each ARB edit -- regenerated `app_localizations.dart` and `app_localizations_en.dart`.
- `flutter test test/features/sync/push_sheet_test.dart --plain-name "the list section reads"` -- passed on the old code; red with only `.toUpperCase()` removed (`Found 0 widgets with text "BOOKMARKS"`, push_sheet_test.dart:926); green with the ARB in caps.
- `flutter test test/features/sync/` (app) -- 174 passed, 1 skipped, after the review patches (173 before the test split).
- `cargo make --allow-private test-dart-analyze` -- 0 findings (before and after the review patches).
- `dart format --set-exit-if-changed lib test widgetbook` (app) -- 0 changed.
- No Rust, FFI, schema or jj verb change: no cargo test, clippy, codegen or parity oracle. No full gate (gate rule of this run).

**Witnesses:** No change of behaviour in this run: English reads exactly as before, so the two new pin tests ("the list section reads BOOKMARKS without a tag", "… BOOKMARKS AND TAGS once a tag is listed") pass on the old code too; they went red only when `.toUpperCase()` was removed without the ARB caps.

## Auto Run Result

Status: built

**Items:**
1. Fixed (7c8268c18cfe0cedb015f7e55687c2783edde518). The ARB entries `pushSheetBookmarks` and `pushSheetBookmarksAndTags` now hold "BOOKMARKS" and "BOOKMARKS AND TAGS", their descriptions say they are shown as written, in capitals, and `_SectionHeader` no longer calls `.toUpperCase()`. English reads as before.

**Summary:** No code upper-cases the push sheet's section label any more; a translation chooses its own case. Two widget tests pin both labels.

**Files changed:**
- `app/lib/l10n/app_en.arb` -- the two values in capitals; descriptions say "shown as written, in capitals"
- `app/lib/l10n/app_localizations.dart`, `app/lib/l10n/app_localizations_en.dart` -- regenerated by `flutter gen-l10n`
- `app/lib/src/features/sync/push_sheet.dart` -- `_SectionHeader` drops `.toUpperCase()`
- `app/test/features/sync/push_sheet_test.dart` -- one pin test per label

**Review findings:** 12 findings (high 0, medium 0, low 7, false 5). Patched 3 low: the ARB descriptions' wrong "caps label style", the test's dispose of a mounted rig, the missing check that the other label is absent. Deferred 3 low, all pre-existing: `ZsType.caps` and the immutable-heads summary still change the case of translated text; the section label is not a VoiceOver heading. Rejected: a lint against reintroduced `.toUpperCase()` (invisible in English, new tooling for a one-line item); the test as a witness, the missing Witnesses line and the missing Auto Run Result (no code defect, or written at Finalize); the test not telling ARB caps from code caps (indistinguishable in English by design).

**Follow-up review recommended:** false. Patched by verdict: high 0, medium 0, low 3.

**Verification:** see Checks run above; the full gate is left to the story loop.

**Residual risks:** none known for this item. Other code still changes the case of translated text (see `deferred`).
