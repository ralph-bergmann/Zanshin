---
title: 'The push toast sums up bookmarks skipped because their commits are not ready [fix] [UI]'
type: bugfix
ticket: '103'
created: '2026-12-13'
status: built
baseline_revision: 'e18f51da6d89099970f8e78fb97334a3aae2d844'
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
deferred: []
---

<intent-contract>

## Intent

**Traces:** R19

**Problem:** Since Story 14.100 the push toast sums up refs that jj refuses for the same reason on the same remote. Refs skipped because a commit is not ready (no description, no author, conflicts, private) are left out of that, so a push that skips many of them still fills the toast with up to 12 lines.

**Approach:** From three refs of one kind whose commits have exactly the same reasons, the push toast says it once, with their number: "Won't push 30 bookmarks with a commit that has no description". The bell's list keeps every warning of jj's.

## Boundaries & Constraints

**Always:**
- The reasons come from `PushCommitRejection.reasonKinds`, never from jj's text. A message may only be compared for equality, to find the warning that belongs to a row.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change what the push does, the clauses of Story 14.100, what the Push window shows, the toasts of other verbs, or the toast's tone, its Undo and its 12-line limit.
- Publish the design system to claude.ai. Only the repo files change.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Edit files with Edit/Write only, never with sed, perl, python, heredocs or inline scripts through Bash.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R19 | No description | 30 bookmarks | `Won't push 30 bookmarks with a commit that has no description` | none |
| R19 | No author or committer | 30 bookmarks | `Won't push 30 bookmarks with a commit that has no author and/or committer set` | none |
| R19 | Conflicts | 30 bookmarks | `Won't push 30 bookmarks with a commit that has conflicts` | none |
| R19 | Private | 30 bookmarks | `Won't push 30 bookmarks with a commit that is private` | none |
| R19 | Several reasons | 30 bookmarks, no description and conflicts | `Won't push 30 bookmarks with a commit that has no description and has conflicts` | none |
| R19 | All four reasons | 30 bookmarks | the four reasons in jj's order, each joined with " and " | none |
| R19 | Tags | each row above | "tags" in place of "bookmarks" | none |
| R19 | One or two refs | two without a description | jj's own texts | none |
| R19 | Several groups | 3 without a description, 3 with conflicts, 1 with both | two clauses and one text of jj's | none |
| R19 | Two kinds | 2 bookmarks and 2 tags without a description | jj's four texts: no group has three | none |
| R19 | With Story 14.100's reasons | 3 without a description, 3 new on `origin` | this story's clause and `Refusing to create 3 new remote bookmarks on origin` | none |
| R19 | Two remotes | 3 bookmarks skipped on both | one clause with the number 3 | none |
| R19 | Two remotes, different commits | 2 bookmarks, on each remote another commit without a description | jj's four texts: two refs, not four | none |
| R19 | The bell | any row above | every warning of jj's, joined as today | none |

</intent-contract>

## Code Map

- `app/lib/src/features/sync/sync_model.dart` -- `_summedUpWarnings` (1509) groups the rows by `(ref.kind, refusal.kind, remote)` into a set of messages, counts the messages and gives each warning of a group of `_summedUpFrom` (3) the same clause; `_remoteIn` and `_skippedText` follow. The only code to change. `_pushedEntry` (1258) uses it for the toast; the list's `listText` keeps `result.warnings`, so the bell and VoiceOver need no change.
- `packages/zanshin_core/lib/src/ffi/git_push_result.dart` -- `PushCommitRejection.reasonKinds` (jj's order), `.message`; `PushRejectReason` {noDescription, noAuthor, conflicts, private}. Read only.
- `crates/zanshin-jj/src/push.rs` -- `classify_skipping` (1489): a ref is refused or its commits are checked, never both; a rejected one gives one `jj.push_commit_skipped` warning with the row's `rejection.message`: "Won't push bookmark|tag NAME: commit HASH REASONS", reasons joined with " and " (`Rejected::skipped`, 650). `validate` (742) names the first commit that is not ready in what this remote lacks, so one ref can have another commit on another remote. Read only.
- `app/lib/src/features/shell/shell_toasts.dart` -- `toastWithWarnings` (947) shows an equal message once, at its first place. Read only.
- `app/lib/l10n/app_en.arb` -- `toastPushSkipped…` (2775–2799) are the pattern; `toastListAnd` (1414) is "{head} and {last}". Run `flutter gen-l10n` in `app/` after the edit and commit the generated files.
- `app/test/features/sync/sync_island_test.dart` -- group "a push that skips refs" (1369): a loop over the clauses with 30 refs (toast, VoiceOver, list row) and a loop over scenarios; `_skippingPush` (1623) derives one warning per row, as the bridge does; `_undescribed` (1677) is the row of a commit without a description.
- `app/test/helpers/fake_remote_sync.dart` -- `rejected(reasons)` (510) gives a rejection with jj's words in `.reasons` and the abort path's message; a skipped row has the other message above.
- `app/test/features/sync/remote_sync_test.dart` -- "a push to the remote that is not jj's default sums up three new bookmarks; the list names each" (311) is the pattern for the real worker.
- `app/widgetbook/folders/sync.dart` -- `_pushedSkipping` (384) feeds the use case "Push warning".

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/sync/sync_island_test.dart` -- add a widget test per matrix row, with the toast, the VoiceOver text and the list's row as the existing tests check them; make `_undescribed` take reasons, kind and commit instead of adding a second helper; see them fail -- the witnesses
- [x] `app/test/features/sync/remote_sync_test.dart` -- add a test over a real worker: remotes `fork` and `origin`, a push with `PushMode.all` to `fork` (not jj's default), `a`, `b` and `c` on `@` without a description; the toast sums up, the list's row names all three with jj's text; see it fail -- the witness for jj's rows and warnings
- [x] `app/lib/l10n/app_en.arb` and the generated `app/lib/l10n/app_localizations*.dart` -- add the clause with `count`, `kind` and `reasons`, and one string per reason -- the wording
- [x] `app/lib/src/features/sync/sync_model.dart` -- group the rejected rows by kind and reasons beside the refused ones, and count refs by name -- the fix
- [x] `app/widgetbook/folders/sync.dart` -- let the push of "Push warning" also skip some bookmarks whose commits have no description -- the visual check
- [x] `_bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md` and `design_system/readme.md` -- say when a toast sums these refs up; add a dated readme entry after the last one -- requirement 9

**Acceptance Criteria:**
- R19: WHEN a push skips three or more refs of one kind whose commits have exactly the same reasons, the toast shall show one clause with their number instead of jj's warnings about them.
- R19: WHEN a commit has several reasons, the clause shall name them all in jj's order, joined with "and".
- R19: WHEN a push skips one or two refs with the same reasons, the toast shall show jj's own text.
- R19: WHEN refs are skipped with different reasons or of both kinds, the toast shall treat each group by itself.
- R19: WHEN a ref is skipped on several remotes for the same reasons, the toast shall count it once.
- R19: The push's row in the bell's list shall show every warning of jj's, as before this change.
- R19: VoiceOver shall read the toast's summed-up text.
- R19: `Toast.prompt.md` shall say when a toast sums these refs up.

## Implementation Notes

## Plan Change Log

## Review Triage Log

### 2026-12-13 — Review pass
- verdicts: 19 findings — high 0, medium 2, low 12, false 5, maybe-false 0
- findings:
  - Blind hunter
    - `[false]` `[reject]` `_reasonsText` throws on an empty reason list — no push sends one: `validate` (`crates/zanshin-jj/src/push.rs`) builds a rejection only when `reasons` is not empty, and the bridge sends the kinds with it.
    - `[low]` `[reject]` the group's key holds display text, and its last field has two meanings — it would matter only where two reasons have one translation; English is the only locale, and a key of its own needs another type. The typedef's comment says both meanings.
    - `[low]` `[reject]` the clause is put together from parts of a sentence, which some languages cannot translate — the app is English only, and several reasons in any combination need parts; the descriptions say where each part goes.
    - `[low]` `[patch]` the description of `toastListAnd` leaves out its new use — it now names the reasons of `toastPushSkippedNotReady`.
    - `[false]` `[reject]` the clause does not name the commit — Ralph decided the wording, also for bookmarks that all stand on one commit (ticket, Notes); `Toast.prompt.md` says that the bell's row keeps every warning, which names the commit.
    - `[medium]` `[patch]` no test for a group that reaches three only across the remotes — one scenario added, seen red with the remote in the group's key.
    - `[low]` `[reject]` one ref with different reasons on two remotes has no test and no text — each group goes by itself (requirement 5), and `Toast.prompt.md` says that a ref counts once "for the same reasons". A remote that lacks other commits than the next one is rare.
    - `[low]` `[reject]` counting names rests on a stand-in only — `validate` takes each remote's own known commits and names the first commit that is not ready among the others, so the stand-in's two commits are what jj says there. The ticket asks for a widget test for requirement 6.
    - `[low]` `[patch]` the comments of the shared test helper do not say what it does, and the new test does not say why only `main` goes — both corrected.
    - `[low]` `[reject]` the catalogue's `_noDescription` gives two messages by an optional parameter — demo data with one caller; the comment says both.
    - `[low]` `[reject]` the "Several lines" item of `Toast.prompt.md` is long — true, and it was before; the new sentence stands beside the one it extends.
  - Edge case hunter
    - `[false]` `[reject]` a rejection with empty `reasonKinds` throws — the same claim as the first one, with the same refutation.
  - Verification gap
    - `[medium]` `[patch]` no test covers refs spread unevenly over two remotes — the same gap as the blind hunter's, closed by the same scenario.
  - Intent alignment (it found no requirement without code)
    - `[low]` `[reject]` the real-worker test pushes with `--all`, the ticket's "Verify" line means the bare push — the ticket's table asks for "a push that skips three bookmarks on commits without a description"; the toast code is the same for both. What this means for the app check stands under "Residual risks".
    - `[low]` `[reject]` the real-worker test has all three bookmarks on one commit — decided as the same case (ticket, Notes); a widget test has three commits.
    - `[low]` `[reject]` one ref with different reasons per remote counts in two groups — as above: each group goes by itself.
    - `[low]` `[reject]` no widget test has three undescribed bookmarks and nothing else — the test over a real worker has exactly that, and the widget tests have 30 and several mixtures.
    - `[false]` `[reject]` empty reasons throw — the same claim as the first one; the audit itself found no push that reaches it.
    - `[false]` `[reject]` "seen failing before the change" cannot be read from the diff — it stands under "Witnesses", as the run's rule asks.

## Design Notes

Keep one function and one loop. A group needs its ref names (the count) and its messages (to find the warnings): today the number of messages is the number of refs, but with rejections one ref can have two messages. The key must hold the reasons by value; a Dart list has no value equality, so use the joined reason text as the key's last field, where a refusal has its remote.

```dart
// origin: a, b, c rejected for [noDescription]; d for [noDescription, conflicts]
// "Pushed main to origin · Won't push 3 bookmarks with a commit that has no description · Won't push bookmark d: commit … has no description and has conflicts"
```

The remote is not part of a rejected group: the clause names none.

## Verification

**Commands:**
- `cargo make test-app test/features/sync` -- expected: all pass
- `cargo make test-app test/features/notifications test/features/shell test/l10n test/widgetbook test/architecture` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed app/lib app/test app/widgetbook` -- expected: nothing changed

**Manual checks (if no CLI):**
- Catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`), `sync/sync-island/push-warning`, light and dark: the toast shows both clauses with their numbers and does not overflow.

**Witnesses** (each seen red):
- `sync_island_test.dart`, group "a push that skips refs", the twelve tests `"Won't push 30 … with a commit that …": the toast and VoiceOver say it once, the list keeps every warning behind "Show more"` (four reasons, two of them together, all four; bookmarks and tags) -- without the change the toast's assertion failed: `Expected: … Won't push 30 bookmarks with a commit that has no description`, `Actual: … Won't push bookmark b0: commit cccccccccccc has no description · …`. The assertions behind it (VoiceOver, the list's row) were not seen red one by one; the list's text is unchanged.
- The same group, "three without a description, three with conflicts, one with both: each group by itself", "three without a description and three new on origin: a clause for each" and "three bookmarks without a description on two remotes, the same commit on each" / "… another commit on each: three, not six" -- without the change the toast had jj's text per ref.
- The same group, the rows where nothing is summed up, pass without the change, so each was seen red against a broken rule: "two bookmarks without a description" with a threshold of two (`Actual: … Won't push 2 bookmarks with a commit that has no description`); "two bookmarks and two tags without a description" with the kind left out of the group (`Actual: … Won't push 4 bookmarks …`); "two bookmarks on two remotes, another commit without a description on each" with the messages counted instead of the names (`Actual: … Won't push 4 bookmarks …`). With the messages counted, "three bookmarks …, another commit on each" said 6.
- `remote_sync_test.dart`, "a push of all to fork sums up three bookmarks on an undescribed commit; the list names each" (real worker, `--remote fork --all`, default `origin`) -- without the change: `Expected: 'Pushed main to fork · Won't push 3 bookmarks with a commit that has no description'`, `Actual: 'Pushed main to fork · Won't push bookmark a: commit 4cef8d119291 has no description · …'`.

- `sync_island_test.dart`, "two bookmarks without a description on each of two remotes, one on both: three together" (added in the review) -- with the remote put into the group's key: `Expected: … Won't push 3 bookmarks with a commit that has no description`, `Actual: … Won't push bookmark a: commit cccccccccccc has no description · …`. No other test failed with that rule broken.

**Checks run** (on the final code, after the review's patches; the catalogue before them, they changed no product code):
- `cargo make test-app test/features/sync` -- 483 passed.
- `cargo make test-app test/features/notifications test/features/shell test/l10n test/widgetbook test/architecture` -- 911 passed.
- `cargo make --allow-private test-dart-analyze` -- 0 findings.
- `dart format --set-exit-if-changed app/lib app/test app/widgetbook` -- nothing changed.
- Catalogue, `sync/sync-island/push-warning` in `paper` and `night`, in a copy of the debug app with its own bundle id: two lines, "Pushed main to origin · Refusing to create 30 new remote bookmarks on origin · Won't push 12 bookmarks with a commit that has no description", with Undo and ×, no overflow.
- Not run: the full gate (gate rule of this run). No Rust, schema or `zanshin_core` file changed.

## Auto Run Result

Status: built

**Summary:** From three bookmarks, or three tags, whose commits are not ready for exactly the same reasons, the push toast says the reasons once with their number. One or two keep jj's text. A ref counts once, whatever the number of remotes. The push's row in the bell's list keeps every warning of jj's.

**Files changed:**
- `app/lib/src/features/sync/sync_model.dart` -- groups the skipped refs whose commits are not ready by kind and reasons, beside the refused ones, and counts refs by name.
- `app/lib/l10n/app_en.arb`, `app_localizations.dart`, `app_localizations_en.dart` -- the clause and four reasons.
- `app/test/features/sync/sync_island_test.dart` -- 20 widget tests.
- `app/test/features/sync/remote_sync_test.dart` -- one test over a real worker; it shares a helper with the test of Story 14.100.
- `app/widgetbook/folders/sync.dart` -- "Push warning" also skips 12 bookmarks without a description.
- `_bmad-output/implementation-artifacts/design_system/` -- `Toast.prompt.md` and `readme.md` say when a toast sums these refs up. Not published.

**Review findings:** 19 findings from four lenses.
- Patched: 3 entries, 1 medium (a test for refs spread unevenly over two remotes; two lenses found it) and 2 low (a string's description; comments of a test helper).
- Deferred: none.
- Rejected: 15. Each stands with its reason in the Review Triage Log: 10 low ones and 5 false ones.

**Follow-up review recommended:** no. No patched entry was high and only one was medium; the patches changed tests, comments and a description, no behaviour.

**Verification:** 483 sync tests and 911 tests of the notifications, the shell, the strings, the catalogue and the architecture pass; the analyzer has 0 findings; the format check changes nothing. Every change of behaviour has a test seen red without it ("Witnesses" above).

**Residual risks:**
- The full gate has not run; the story loop runs it at its end.
- The check in the real app is open (the ticket's "Verify" line). The three bookmarks must already be tracked on the remote, or the push must be *All*: jj checks first whether a bookmark is new there, so a plain push of new bookmarks shows Story 14.100's "Refusing to create …" clause.
