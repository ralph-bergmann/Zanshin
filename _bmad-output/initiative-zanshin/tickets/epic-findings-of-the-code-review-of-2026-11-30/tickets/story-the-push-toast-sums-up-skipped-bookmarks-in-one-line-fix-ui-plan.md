---
title: 'The push toast sums up skipped bookmarks in one line [fix] [UI]'
type: bugfix
ticket: '100'
created: '2026-12-13'
status: done
baseline_revision: 'd6b936e0fe7a638b9e24b2bb9415bfbbacd663c7'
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
  - _bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      A push that skips many bookmarks because their commits are not ready (no description, no author, conflicts) still fills the toast, up to 12 lines.
    evidence: |-
      The bridge gives one `jj.push_commit_skipped` warning per bookmark, and the row has a `rejection` but no `refusal`, so the push toast never sums it up. Story 14.100 keeps jj's text for these warnings on purpose (requirement 6); summing them up needs a decision on the wording, as one commit can have several reasons.
    location: >-
      app/lib/src/features/sync/sync_model.dart, _summedUpWarnings
    severity: low
    resolved: >-
      2026-12-14 — fixed (Story 14.103, commit daafbd9a): from three such bookmarks on, the toast says the reasons once
      with their number.
---

<intent-contract>

## Intent

**Traces:** R19

**Problem:** A push warns once for every ref it skips, and the toast joins all these warnings, up to 12 lines. With 30 bookmarks that are not on the remote yet, each push of `main` shows a toast that covers the lower part of the graph.

**Approach:** From three refs of one kind skipped for the same reason on the same remote, the push toast says it once, with their number. The bell's list keeps every warning of jj's.

## Boundaries & Constraints

**Always:**
- The reason comes from `PushRef.refusal.kind`, never from parsing jj's text. A message may only be compared for equality, to find the warning that belongs to a row.
- "Conflicted here" and "Deleted here" name no remote: a ref skipped on several remotes counts once there.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change what the push does, the toast's tone, its Undo or its 12-line limit, what the Push window shows, or the toasts of other verbs.
- Publish the design system to claude.ai. Only the repo files change.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R19 | New on the remote | 30 bookmarks, `newRemote`, on `origin` | `Refusing to create 30 new remote bookmarks on origin` | none |
| R19 | Not tracked there | 30, `remoteUntracked` | `30 non-tracking remote bookmarks exist on origin` | none |
| R19 | Conflicted here | 30, `localConflicted` | `30 bookmarks are conflicted` | none |
| R19 | Conflicted on the remote | 30, `remoteConflicted` | `30 bookmarks are conflicted on origin` | none |
| R19 | Deleted here | 30, `deleted` | `Refusing to push 30 deleted bookmarks` | none |
| R19 | Tags | the same five reasons | "tags" in place of "bookmarks" | none |
| R19 | One or two refs | two skipped for one reason | jj's own texts | none |
| R19 | Several groups | 3 new on `origin`, 3 new on `upstream`, 1 conflicted | two clauses and one text of jj's | none |
| R19 | Two kinds | 2 bookmarks and 2 tags new on `origin` | jj's four texts: no group has three | none |
| R19 | A ref on several remotes | 2 conflicted bookmarks, pushed to 3 remotes | jj's two texts: each ref counts once | none |
| R19 | Other warnings | 3 skipped refs and a commit without a description | the clause and jj's text about the commit | none |
| R19 | The bell | any row above | every warning of jj's, joined as today | none |

</intent-contract>

## Code Map

- `app/lib/src/features/sync/sync_model.dart` -- `SyncModel._pushedEntry` (line 1259) builds the push toast for the Push window and for `pushNow`; it joins `result.warnings` with `toastWithWarnings`. The only product code that shows them in a toast. Top-level helpers such as `_pushedNamesAndRemotes` stand at the end of the file; the new one belongs beside it.
- `app/lib/src/features/shell/shell_toasts.dart` -- `toastWithWarnings` (946) joins warnings with " · " and shows each distinct message once, at its first place. `ShellToastEntry.listText` (312) and `ShellListText` (272) give the bell's row its own text. `_ToastContent` reads the toast's message for VoiceOver.
- `app/lib/src/features/notifications/notifications_rail_item.dart` -- `_RowBody.build` (316): `listText` goes to `_namesText`, which shows at most 20 names in mono, so it cannot carry 30 warnings; without `listText`, `_toastText` (367) shows `toast.message` folded to two lines.
- `packages/zanshin_core/lib/src/ffi/git_push_result.dart` -- `PushRemote.refs`, `PushRef.kind`, `.refusal`, `PushRefusal.kind`, `.message`. Read only.
- `crates/zanshin-jj/src/push.rs` -- `classify` (483) holds jj's texts; `classify_skipping` (1489) adds one `jj.push_ref_skipped` warning with `refusal.message` and one row with that refusal per skipped ref, so a row's message equals its warning's. A commit that is not ready gives `jj.push_commit_skipped` and a row with a `rejection` and no `refusal`. Read only.
- `app/lib/l10n/app_en.arb` -- `toastPushed` (2768); `moveSheetNothing` shows `{kind, select, tag{…} other{…}}` with `kind.name`. Run `flutter gen-l10n` in `app/` after an edit and commit the generated files.
- `app/test/features/sync/sync_island_test.dart` -- `_islandTest(list: true)` shows toasts and the bell's list together (`rig.said`, `rig.rows`, `rig.model.pushNow`, `spokenIn`).
- `app/test/features/sync/remote_sync_test.dart` -- `repo(remotes: …)` over a real worker; the test "Reload names what changed on the remote that git.fetch names" (266) is the pattern for a toast over a real worker.
- `app/test/helpers/fake_remote_sync.dart` -- `pushResult`, `pushRef`, `rejected`. Its warnings are given apart from the rows; the new tests must derive them from the rows, one per skipped ref with the row's message, as the bridge does.
- `app/widgetbook/folders/sync.dart` -- `_ReloadWarning` and `_IslandStatesModel`, the pattern for a use case with a toast; `_DemoSync.push`.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/sync/sync_island_test.dart` -- add the widget tests for every row of the matrix, the bell's list and VoiceOver, and see them fail -- the witnesses
- [x] `app/test/features/sync/remote_sync_test.dart` -- add a test over a real worker: two remotes, a push in the bare mode to the one that is not jj's default, `main` tracked there and three new bookmarks; the toast sums up, the list text names all three; see it fail -- the witness for jj's rows and warnings
- [x] `app/lib/l10n/app_en.arb` and the generated `app/lib/l10n/app_localizations*.dart` -- add one string per reason with `count`, `kind` and, for three of them, `remote` -- the wording
- [x] `app/lib/src/features/sync/sync_model.dart` -- sum up the toast's warnings by ref kind, refusal kind and remote; give the entry a `listText` with jj's warnings -- the fix
- [x] `app/lib/src/features/notifications/notifications_rail_item.dart`, `app/lib/src/features/shell/shell_toasts.dart` -- a `listText` without names shows its message as a toast's text is shown, folded to two lines; correct the doc comments -- the bell keeps every warning
- [x] `app/widgetbook/folders/sync.dart` -- a use case "Push warning" with a push that skipped 30 new bookmarks -- the visual check
- [x] `_bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md`, `Notifications.prompt.md` beside it, and `design_system/readme.md` -- say when a toast sums up and that the bell's row does not; add the dated readme entry -- requirement 8

**Acceptance Criteria:**
- R19: WHEN a push skips three or more refs of one kind for the same reason on the same remote, the toast shall show one clause with their number instead of jj's warnings about them.
- R19: WHEN a push skips one or two refs for the same reason, the toast shall show jj's own text.
- R19: WHEN refs are skipped for several reasons, on several remotes or of both kinds, the toast shall treat each group by itself.
- R19: The push's row in the bell's list shall show every warning of jj's, with "Show more" where it has more than two lines.
- R19: WHILE a push has warnings that are not about a skipped ref, the toast shall show them in jj's own text.
- R19: VoiceOver shall read the toast's summed-up text.
- R19: `Toast.prompt.md` shall say when a toast sums warnings up.

## Implementation Notes

## Plan Change Log

## Review Triage Log

### 2026-12-13 — Review pass
- verdicts: 23 findings — high 0, medium 2, low 13, false 8, maybe-false 0
- findings:
  - Blind hunter
    - `[low]` `[reject]` "Nothing changed." together with a summed-up warning has no test — the text and its condition are unchanged, and the Push window offers no push for an empty plan (`canPush` needs `!empty`), so users hardly meet it; a test would need a second shape of the test's push helper.
    - `[low]` `[reject]` `_RowBody` drops `after` when `listText` has no names — no producer has empty names and an `after`: the fetch and Reload entries give no `listText` without names, and the push gives `after: null`. `ShellListText`'s comment says that the message is then the whole text. A guard would serve a state nothing reaches.
    - `[low]` `[reject]` `_toastText` compares the toast's tooltip with the list's own message — only the push gives a `listText` without names, and its toast has no tooltip.
    - `[low]` `[reject]` the branch for a `listText` without names has no test in the notifications tests — the sync tests mount the same list row and check its text, its fold and its VoiceOver text; a second test would repeat them.
    - `[low]` `[reject]` the real-worker test covers one reason only — the ticket asks for that one. `classify_skipping` writes one `refusal.message` to the row and to the warning for every reason, and the intent audit compared the tests' texts with `classify`.
    - `[false]` `[reject]` warnings are matched by text although a code is there — a warning with the text of a refused row is the warning about that row; no other warning of a push has such a text, so nothing wrong is replaced.
    - `[low]` `[defer]` many commits that are not ready still fill the toast — real, and excluded by the intent: requirement 6 keeps jj's text for every warning that is not about a skipped ref's refusal. Added to `deferred`.
    - `[low]` `[reject]` the bell's row grows with the number of warnings — the intent asks for every warning there, as today; the row is folded to two lines, as before.
    - `[low]` `[patch]` `Toast.prompt.md` quotes one of the five wordings — the sentence now names all five, and "tags" for tags.
    - `[false]` `[reject]` the bell shows every distinct warning, not every one — it shows each text of jj's once, as before this change; a repeated text adds no information, and no warning is missing.
    - `[low]` `[patch]` a doc comment line in `app/widgetbook/folders/sync.dart` is about 155 characters long — wrapped at 120.
    - `[low]` `[reject]` `_DemoSync.skips` answers a dry run with a finished push — only the use case "Push warning" sets it, and that one opens no Push window; a guard would serve a state nothing reaches.
    - `[false]` `[reject]` the new strings have no plural forms — the count is at least three and English is the only locale, so the text is right; the neighbours' `count` placeholders have no `example` either.
    - `[false]` `[reject]` the plan's log sections are empty — true while the review ran; this names no defect in the code.
  - Edge case hunter
    - `[low]` `[reject]` `_RowBody` drops `after` when `listText` has no names — the same finding as above, with the same reason.
  - Verification gap
    - `[medium]` `[patch]` no test notices when "conflicted here" and "deleted here" are grouped per remote — two rows added where the remotes skip different refs, both seen red with the remote back in the group key.
  - Intent alignment (it found no requirement that the change contradicts)
    - `[low]` `[reject]` only new bookmarks on one remote reach a real worker — as above: the ticket asks for that case, and the bridge takes both texts from one field.
    - `[low]` `[reject]` no new test pushes from the Push window — its `onPushed` is `SyncModel._pushed`, the same function the tested push ends in.
    - `[medium]` `[patch]` partly overlapping remotes are untested — the same gap as the verification lens's, closed by the same two rows.
    - `[false]` `[reject]` no new assertion for Undo, the 12 lines and the other verbs' toasts — that code is unchanged and has its tests, which pass.
    - `[false]` `[reject]` the ticket's "Verify" step in the real app was not done — it is Ralph's app check; the catalogue showed the toast with 30 bookmarks. No defect in the code.
    - `[false]` `[reject]` "seen failing before the change" stands only in the plan — the run's witness rule asks for exactly that.
    - `[false]` `[reject]` the bell's text of a push now comes from `listText` — the audit itself found text and fold the same.

## Design Notes

One top-level function in `sync_model.dart` maps `result.warnings` for the toast: it groups the rows' `refusal.message`s by (ref kind, refusal kind, remote or null), and for a group of at least three gives each of its warnings the same clause. `toastWithWarnings` already shows an equal message only once, at its first place, so the clause needs no removal logic. Distinct messages equal distinct refs within a group, because each text names its ref.

```dart
// origin: a, b, c refused as newRemote; wip's commit has no description
// jj's warnings: [a…, b…, c…, "Won't push bookmark wip: …"]
// the toast: "Pushed main to origin · Refusing to create 3 new remote bookmarks on origin · Won't push bookmark wip: …"
```

The bell's row uses `listText` with no names. `names` cannot carry the warnings: its list stops at 20.

## Verification

**Commands:**
- `cargo make test-app test/features/sync` -- expected: all pass
- `cargo make test-app test/features/notifications test/features/shell test/l10n test/widgetbook test/architecture` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed app/lib app/test app/widgetbook` -- expected: nothing changed

**Manual checks (if no CLI):**
- Catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`), `sync/sync-island/push-warning`, light and dark: the toast is one or two lines and says the number.

**Witnesses** (each seen red):
- `sync_island_test.dart`, group "a push that skips refs", the ten tests `"…30…": the toast and VoiceOver say it once, the list keeps every warning behind "Show more"` -- without the change: `Expected: … Refusing to create 30 new remote bookmarks on origin`, `Actual: … Refusing to create new remote bookmark b0@origin · …`. The assertions behind the toast's were seen red one by one: VoiceOver with the toast's assertion taken out and jj's warnings shown as before (`Differ: to create 30 new rem… / to create new remote…`); the list's row with `listText` taken out (the row showed the toast's summed-up text).
- The same group, "several groups: each by itself", "three deleted bookmarks on two remotes: three, not six" and "a commit without a description too: jj's text about it stays" -- without the change, the toast had jj's text per ref.
- The same group, the rows where nothing is summed up, pass without the change, so each was seen red against a broken rule: "two refs" with a threshold of two; "two bookmarks and two tags" with the kind left out of the group; "two conflicted bookmarks on three remotes" with refs counted per remote.
- The same group, "two deleted bookmarks on each of two remotes, one on both: three together" and the same with "conflicted" -- with the remote put back into the group's key for these two reasons: `Expected: … Refusing to push 3 deleted bookmarks`, `Actual: … Refusing to push deleted bookmark a · …`; `Expected: … 3 bookmarks are conflicted`, `Actual: … Bookmark a is conflicted · …`.
- `remote_sync_test.dart`, "a push to the remote that is not jj's default sums up three new bookmarks; the list names each" (real worker, `--remote fork`, default `origin`) -- without the change: `Expected: 'Pushed main to fork · Refusing to create 3 new remote bookmarks on fork'`, `Actual: 'Pushed main to fork · Refusing to create new remote bookmark a@fork · …'`; with `listText` taken out, its assertion on the list's row failed.

**Checks run** (on the final code):
- `cargo make test-app test/features/sync` -- 462 passed, after the review's patches.
- `cargo make test-app test/features/notifications test/features/shell test/l10n test/widgetbook test/architecture` -- 897 passed, after the review's patches.
- The same with `test/features/graph/graph_toasts_test.dart` -- 974 passed, before the review's patches, which changed no product code.
- `cargo make --allow-private test-dart-analyze` -- 0 findings, after the review's patches.
- `dart format --set-exit-if-changed app/lib app/test app/widgetbook` -- nothing changed, after the review's patches.
- Catalogue (before the review's patches), `sync/sync-island/push-warning` in `paper` and `night`, in a copy of the debug app with its own bundle id: one line, "Pushed main to origin · Refusing to create 30 new remote bookmarks on origin", with Undo and ×.
- Not run: the full gate (gate rule of this run). No Rust, schema or `zanshin_core` file changed.

## Auto Run Result

Status: built

**Summary:** From three bookmarks, or three tags, skipped for the same reason on the same remote, the push toast says the reason once with their number. One or two, and every other warning, keep jj's text. A ref that is conflicted or deleted here counts once across remotes. The push's row in the bell's list keeps every warning, folded to two lines behind "Show more".

**Files changed:**
- `app/lib/src/features/sync/sync_model.dart` -- groups the skipped refs by kind, reason and remote, sums up the toast's warnings, and gives the bell's row jj's own texts.
- `app/lib/src/features/notifications/notifications_rail_item.dart` -- shows a list text without names as a toast's text is shown.
- `app/lib/src/features/shell/shell_toasts.dart` -- doc comments of the list text.
- `app/lib/l10n/app_en.arb`, `app_localizations.dart`, `app_localizations_en.dart` -- five strings, one per reason.
- `app/test/features/sync/sync_island_test.dart` -- 18 widget tests.
- `app/test/features/sync/remote_sync_test.dart` -- one test over a real worker.
- `app/widgetbook/folders/sync.dart` -- the use case "Push warning".
- `_bmad-output/implementation-artifacts/design_system/` -- `Toast.prompt.md`, `Notifications.prompt.md` and `readme.md` say when a toast sums up. Not published.

**Review findings:** 23 findings from four lenses.
- Patched: 3 entries, 1 medium (tests for refs that differ between the remotes; two lenses found it) and 2 low (all five wordings in `Toast.prompt.md`; a doc comment wrapped at 120).
- Deferred: 1 low (many commits that are not ready still fill the toast; requirement 6 keeps jj's text for them).
- Rejected: 18. Each stands with its reason in the Review Triage Log: 10 low ones that no user or caller meets or that other tests already cover, and 8 false ones.

**Follow-up review recommended:** no. No patched entry was high and only one was medium; the patches changed tests, a comment and a document, no product code.

**Verification:** 462 sync tests and 897 tests of the notifications, the shell, the strings, the catalogue and the architecture pass; the analyzer has 0 findings; the format check changes nothing. Every change of behaviour has a test seen red without it ("Witnesses" above).

**Residual risks:**
- The full gate has not run; the story loop runs it at its end.
- The bell's row was checked by widget tests only, not on screen.
- The check in the real app with three or more new bookmarks is open (the ticket's "Verify" line).
