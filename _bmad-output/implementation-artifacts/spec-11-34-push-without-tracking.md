---
title: 'Story 11.34 — Push without thinking about tracking: new bookmarks just push; a row asks only when the remote has a different bookmark of that name'
type: 'feature'
created: '2026-11-28'
status: 'done'
baseline_revision: 'a060441916ee58b244172fa080b0ab3c0cb00d47'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md'
warnings: ['oversized']
deferred:
  - summary: >-
      Push tracks the to-track rows before a commit check the real push may refuse, and the sign-on-push preview leaves their commits out.
    evidence: |-
      The sheet's check dry-runs the request without the to-track names (a dry run cannot simulate jj bookmark track without a non-CLI GitPushArgs flag), so a private, undescribed or conflicted commit on such a row fails only at the real push, after the tracking ran and stayed; signPlan comes from the same trimmed dry run.
    location: >-
      app/lib/src/features/sync/push_sheet_model.dart (_dryRun, signPlan, push)
    severity: medium
    resolved: >-
      2026-11-29 — fixed (spec-11-34-closing-track-preview-dry-run, commit 2dea1257): the sheet's check is now one full dry run that tracks the to-track symbols in the planning transaction first (`GitPushArgs.track_bookmarks` / `track_tags`), so commit checks and the sign plan cover those rows before any tracking runs.
  - summary: >-
      A row untracked-equal or local-ahead on one chosen remote and new on another is tickable, but after the track the push refuses the new remote ref there.
    evidence: |-
      Before tracking, allow_new = !has_tracked_remote is true, so --bookmark shows no explicit refusal on the second remote; once the first remote is tracked, jj refuses "Refusing to create new remote bookmark …@<second>" — after the tracking operation ran.
    location: >-
      app/lib/src/features/sync/push_sheet_model.dart (tickable, tracks); crates/zanshin-jj/src/push.rs explicit_refusal
    severity: medium
  - summary: >-
      The real-op witnesses (track then push as two operations, the toast's Undo taking back only the push, the real app with a bare remote and a second clone) are not exercised beyond fakes.
    evidence: |-
      Model and widget tests check the order of FakeRemoteSync.log entries; no test reads the op log or runs RepoRemoteSync.trackTags/rename against a repository; the story's third witness (real app) was not run unattended.
    location: >-
      app/test/features/sync/push_sheet_model_test.dart; app/lib/src/features/sync/remote_sync.dart
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Problem:** The Push sheet shows jj's "Refusing to create new remote bookmark" with a Track chip for a new bookmark, although ticking it sends `--bookmark`, which tracks it; an untracked same-name remote bookmark is always refused with Track, whatever the ancestry; the bulk chips' tooltips repeat their label; with nothing ticked the sheet shows jj's "Nothing changed.".

**Approach:** Build to the Feedback Study section 7 / DS `PushDialog` (sync #35). The bridge classifies an untracked same-name remote ref by ancestry (equal, local ahead, remote ahead, diverged) on `PushRef`. The sheet hides new-remote skips, lets equal/local-ahead untracked rows tick (Push tracks them first, one `jj bookmark track` / `jj tag track` operation per line shown above the push line), blocks remote-ahead/diverged rows with a note and actions ("Bring it in", "Rename mine…"), rewrites the bulk-chip tooltips and the empty text.

## Boundaries & Constraints

**Always:** "As jj git push" stays exactly bare `jj git push` (label and meaning). jj's own text stays verbatim where it is still shown; Zanshin's notes hang off the bridge's kinds, never off jj text. Track then push are two operations, tracking first; a push failure after tracking keeps the tracking. The toast's Undo takes back the push (unchanged). Strings go through `app_en.arb`. Every jj command shown is real, shell-quoted (`jjCommand`, `remoteBookmarkSymbol`). The ancestry rule is jj-core's ref merge: equal / one target an ancestor of the other / diverged, by jj-lib's index (`is_ancestor`).

**Never:** No change to what jj pushes or to jj's dry-run checks; no new `GitPushArgs` flag (the bridge replicates the CLI). Do not touch the Bookmarks panel's Track/Untrack (10.44) or the post-conversion toast's Track (sync #19). No "Up to @" label. No new window kind.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| New bookmark | `fresh` local only; bare plan skips it (`newRemote`), `--all` pushes it, no explicit refusal | Row unticked in "As jj git push", no refusal line, no Track chip, no help, no "skipped" pill; ticked → `jj git push --bookmark fresh` | — |
| New bookmark tracked on another remote | explicit refusal `newRemote` (allow_new false) | Unchanged from today: refused line, help, Track chip | — |
| Untracked, equal | `side` == `side@origin` (untracked) | Tickable; footer shows `jj bookmark track side@origin` above `jj git push --bookmark side`; Push runs track, then push | Track fails → push not run, error note, sheet stays ready |
| Untracked, local ahead | `side` descends from `side@origin` | As equal; remote line shows "move forward from … to …" | Push fails after track → tracking stays, error note |
| Untracked, remote ahead | `side@origin` descends from `side` | Not tickable; note "origin’s side is ahead of yours — there is nothing to push."; pill "behind"; chip "Bring it in" (`jj bookmark track side@origin`) | Fix-it error on the row, as today |
| Untracked, diverged | neither an ancestor | Not tickable; note "origin already has a different side."; pill "diverged" (warn); chips "Bring it in" and "Rename mine…" (bookmarks only) | Rename error on the row |
| Untracked tag | tag rows of the four cases | Same rules; `jj tag track`; no "Rename mine…" | — |
| Nothing ticked | custom mode, nothing sent | "Nothing to push. Tick a bookmark, or push @ as a new one." (`bookmark or tag` with tags; the change part only with a change row, naming its rev) | — |
| Only to-track rows ticked | nothing else named | Push enabled without a dry run (nothing left to check) | — |

</intent-contract>

## Code Map

- `crates/zanshin-jj/src/push.rs` -- `PushRef :229` (add `untracked: Option<PushUntracked>`, doc of `before`/`after`); `Row :704`; `classify :423` (untracked refusal `:454-465`); `classify_skipping :1341` (Err branch `:1372`, has `validator.repo`); `classify_explicit :1390` (Err branch `:1404`; callers `:1668`, `:1693` hold `inputs.mutated`); `render_row :1995` (action from `update`); `RemotePlan::push :723`. Unit tests at `:2344` area.
- `crates/zanshin-jj/src/lib.rs:138` -- re-export list: add `PushUntracked`.
- jj-core `refs.rs:199-216` (`classify_ref_push_action`: an untracked present remote ref with a resolved local target is `RemoteUntracked`, equal targets included because `tracked_target()` is absent) -- read-only evidence.
- `schemas/envelope.fbs:2482-2531` -- append `enum PushUntracked : ubyte { None, Equal, LocalAhead, RemoteAhead, Diverged }` and `untracked: PushUntracked;` at the END of `table PushRef`; update its doc.
- `crates/zanshin-ffi/src/push.rs:153-200` -- `build_ref` maps the field; mapping test like `:601`.
- `packages/zanshin_core/lib/src/ffi/push.dart:143-290, 530-570` -- `PushUntracked` enum, `PushRef.untracked` (null for `None`), decode; export it in `packages/zanshin_core/lib/zanshin_core.dart:~101`; test `packages/zanshin_core/test/ffi/push_test.dart`.
- `app/lib/src/features/sync/remote_sync.dart` -- port: add `trackTags(symbols)` (`RepoHandle.tagTrack`) and `rename(oldName, newName)` (`RepoHandle.bookmarkRename`).
- `app/lib/src/features/sync/push_sheet_model.dart` -- `explicitRefusalOf :360`, `skippedOn :348`, `tickable :377`, `request :160`, `checking/checkError/emptyRemotes/signPlan/canPush :193-217`, `_recheck :500`, `push :533`, `track :460`, `_fix :469`.
- `app/lib/src/features/sync/push_sheet.dart` -- `_Body` empty text `:286-287`; `_SectionHeader.bulk` tooltips `:308-358`; `_Row :368-446` (subs, pill); `_Refused`/`_fixFor :454-540` (unchanged for remaining refusals); `_Footer` command `:861-880`; `_Sub`, `_RemoteLine`.
- `app/lib/src/features/graph/graph_name_sheet.dart` (`GraphNameSheet`), `graph_card_menu.dart:109` (`GraphNameRequest`), `graph_actions.dart:551` (`GraphBookmarkRename`), `graph_ref_popover.dart:13` (`GraphRefAnchor`) -- reuse for "Rename mine…"; host pattern: `app/lib/src/features/bookmarks/list_rail_item.dart:160-192` (root-overlay `OverlayPortal`, `closing`/`onClosed`). sync → graph is one-way (graph imports nothing from sync), so the layer guard holds.
- `app/lib/l10n/app_en.arb:2620-2797` -- push strings; `flutter gen-l10n` after edits.
- Tests: `app/test/helpers/fake_remote_sync.dart` (`pushRef` gains `untracked`, fake gains `trackTags`/`rename` logging), `app/test/features/sync/push_sheet_model_test.dart`, `push_sheet_test.dart` (`:428-500` Track tests, `:687` untracked row change), `crates/zanshin-jj/tests/it/push.rs` (world: `side@origin` is untracked after the clone; `refused_refs_carry_the_cli_message_and_hint :369`), `app/widgetbook/folders/sync.dart:206` (`_DemoSync` implements the port).

## Tasks & Acceptance

**Execution:**
- `crates/zanshin-jj/src/push.rs` + `lib.rs` -- add `pub enum PushUntracked { Equal, LocalAhead, RemoteAhead, Diverged }`, `Row.untracked` and `PushRef.untracked`; a helper classifies an untracked present remote ref whose local and remote targets are both normal (else `None`) with the index's `is_ancestor`; fill it in the Err branches of `classify_skipping` and `classify_explicit` when the refusal kind is `RemoteUntracked`; for `LocalAhead` the row's `update` becomes `Diff(remote, local)` so `render_row` reports before/after and "move forward" -- the bridge carries the ancestry the sheet needs.
- `crates/zanshin-jj/tests/it/push.rs` -- one test: `side` set equal to, ahead of, behind and diverged from `side@origin`; the `--all` dry run's `side` row carries each `untracked` value (and before/after only when local ahead).
- `schemas/envelope.fbs`, then `cargo make codegen` -- the wire enum and field; commit the generated files.
- `crates/zanshin-ffi/src/push.rs` -- map `untracked` (absent → `None`); extend the enum-mapping test.
- `packages/zanshin_core/lib/src/ffi/push.dart`, `zanshin_core.dart`, `test/ffi/push_test.dart` -- decode `untracked`; a decode test.
- `app/lib/src/features/sync/remote_sync.dart`, `app/widgetbook/folders/sync.dart`, `app/test/helpers/fake_remote_sync.dart` -- `trackTags`, `rename` on the port and its implementations; `pushRef(untracked:)`.
- `app/lib/src/features/sync/push_sheet_model.dart` -- `untrackedOf(key)` (chosen remote → `PushUntracked`, from any plan); `blockedOf(key)` (first remote-ahead/diverged); `explicitRefusalOf` ignores a classified `remoteUntracked`; `skippedOn` ignores `newRemote` and classified `remoteUntracked`; `tickable` also needs no block; `tracks` = per sent row, each chosen remote where it is equal/local ahead, as `(kind, symbol, command)`; the check dry-runs the request without the to-track names (none left → no dry run, check passes); `push` runs each track (`track`/`trackTags`, one symbol per call) before the push, inside the same error handling; `track(key, symbol)` picks bookmark or tag by kind; `rename(key, newName)` runs `_sync.rename` through `_fix`.
- `app/lib/src/features/sync/push_sheet.dart` -- bulk-chip tooltips per Story 11.34 item 3 (remotes joined " / ", "bookmark or tag" with tags, the revset variant when `revsets.git-push` differs from `remote_bookmarks(remote=exact:remote)..@`), cmd `jj git push[ --tracked|--all|--deleted]`; a blocked row shows its note (quiet for remote ahead, warn for diverged), the "behind"/"diverged" pill on that remote's line and the action chips with DS tooltips; "Rename mine…" opens `GraphNameSheet` (rename request, anchored beside the row, root overlay of the Push window); the footer shows the track lines above the push line; the empty text replaces "Nothing changed.".
- `app/lib/l10n/app_en.arb` -- the new strings (tooltips, notes, actions and their tooltips, pills, empty text); remove strings this makes unused; `flutter gen-l10n`.
- `app/test/features/sync/push_sheet_model_test.dart`, `push_sheet_test.dart` -- update the Track/new-remote tests to the new behaviour and add the story's widget witnesses.

**Acceptance Criteria:**
- Given the Push sheet in "As jj git push", when it opens, then exactly the bare plan's pushed rows are ticked and the footer reads `jj git push` (with any `--remote`).
- Given a new bookmark, when the sheet shows it, then it has no refusal, help or Track chip, and ticking it puts `--bookmark <name>` in the command and the check passes.
- Given an untracked same-name bookmark that is equal or local ahead, when ticked and Push pressed, then `jj bookmark track <name>@<remote>` runs before the push and the footer showed that line above the push line.
- Given an untracked same-name ref that is remote ahead or diverged, when the sheet shows it, then its checkbox is disabled with the note as the reason, and "Bring it in" (and for a diverged bookmark "Rename mine…") run their verb and re-plan.
- Given any bulk chip, when hovered, then its tooltip shows the plain sentence and the command.
- Given nothing to push, when the sheet is ready, then it shows the new empty text and never "Nothing changed.".

## Spec Change Log

## Review Triage Log

### 2026-11-28 — Review pass
- verdicts: 30 findings — high 0, medium 10, low 10, false 9, maybe-false 1
- findings:
  - `[medium]` `[patch]` (blind) `emptyRemotes`/`signPlan` come from the trimmed dry run, so a remote that only gets to-track rows is named as getting nothing — patched: `PushTrack` carries its remote and `emptyRemotes` leaves those remotes out; the sign plan's gap is deferred with the dry-run shortcut.
  - `[medium]` `[defer]` (blind) Tracking runs before a commit check the real push may refuse, and stays — the spec's chosen shortcut (no non-CLI flag on `GitPushArgs`); deferred with a follow-up.
  - `[medium]` `[patch]` (blind) No re-plan after a track ran and a later track or the push failed: the sheet keeps stale plans and the track lines — patched: `push()` re-plans after such a failure, `pushError` kept; test extended.
  - `[false]` `[reject]` (blind) An equal row ticks into a push that sends nothing — Story 11.34 item 4 says equal ticks and is tracked first.
  - `[false]` `[reject]` (blind) One remote blocks the row everywhere; `untrackedOf` ignores `_chosen` — `--bookmark` names a row for every chosen remote, so a block on one blocks it; the plans are run only for the chosen remotes.
  - `[false]` `[reject]` (blind) Tooltip copy ("origin / upstream", "new ones too", "any branch") — the wording is the story's item 3 and the DS `PushDialog` verbatim.
  - `[low]` `[patch]` (blind) `_defaultGitPushRevset` hand-copies jj's default; nothing feeds it through the comparison — grouped with the verification-gap row below; patched with a widget test.
  - `[low]` `[patch]` (blind) `classify_explicit`'s untracked class has no test — patched: a `--bookmark side` dry run in the Rust ancestry test.
  - `[low]` `[reject]` (blind) The track command is built twice (`_Blocked` and `_track`) — both produce the same text; a cosmetic duplication with no caller diverging today.
  - `[low]` `[reject]` (blind) Rename popover gaps (`id: ''`, confirm closes before the rename ends, no Cancel test, jj warnings dropped) — `id` empty is the popover's documented "none"; a failed rename lands on the row like every fix-it; Cancel/Esc are `GraphNameSheet`'s own tested behaviour.
  - `[medium]` `[patch]` (edge) In a bulk mode `tracks` takes every sent row, so a row pushed to origin and untracked on upstream adds a track line and Push tracks it — patched: `tracks` is empty outside the custom mode; model test added.
  - `[medium]` `[patch]` (edge) In a bulk mode with tracks `_dryRun` turns null and skips the check — same root cause as the row above; fixed by it.
  - `[medium]` `[defer]` (edge) A row untracked-equal/ahead on origin and new on upstream: after the track, `--bookmark` refuses the new remote ref on upstream (allow_new = !has_tracked_remote), after the tracking ran — multi-remote corner; deferred.
  - `[medium]` `[patch]` (edge) `emptyRemotes` names a remote that only gets to-track rows — same as the first blind row; patched there.
  - `[medium]` `[patch]` (edge) Stale plans after a partial failure — same as the blind row; patched there.
  - `[low]` `[reject]` (edge) Rename confirmed while the model is busy is dropped silently — needs a replan to start while the popover is open; unlikely, and the fix adds a guard path.
  - `[low]` `[reject]` (edge) The popover stays open when a replan removes its row — rare, and jj still renames the existing bookmark or refuses with its own text on the row.
  - `[low]` `[patch]` (edge) The empty text offers "push … as a new one" when the change row cannot be ticked — patched: the change variant only while `changeTickable`.
  - `[low]` `[reject]` (edge) With no chosen remote the tooltips read "between  and @" — only with no remote at all, where the plan already shows jj's refusal.
  - `[medium]` `[patch]` (edge, claim) Bare mode's footer gains track lines — same root cause as the bulk-mode `tracks` row; fixed by it.
  - `[medium]` `[patch]` (edge, claim) A bulk request with tracks skips the check — same root cause; fixed by it.
  - `[low]` `[patch]` (verification-gap) The default-revset branch of the bare tooltip is never exercised — patched: widget test with jj's default `revsets.git-push`.
  - `[low]` `[patch]` (verification-gap) One track per remote is unpinned — patched: model tests for two remotes (equal on both → two tracks; diverged on one → not tickable, no tracks).
  - `[maybe-false]` `[defer]` (intent) The real-op witnesses (track + push as two operations, Undo takes back the push, the real app with a bare remote) are not exercised beyond fakes — would be settled by the story's real-app witness; deferred to the loop's final check / Ralph.
  - `[false]` `[reject]` (intent) The dry-run check changes despite the non-goal — the non-goal is jj's checks; the bridge's checks are unchanged, and the sheet's trimmed check is the spec's documented shortcut (deferred row above).
  - `[false]` `[reject]` (intent) An extra empty-text variant without a change row — DS `PushDialog` adds the change part only with a change.
  - `[false]` `[reject]` (intent) "bookmarks and tags" plural in the bare/Deleted tooltips — DS `refsWord` plural forms; the story's "bookmark or tag" is the singular form, used where the sentence is singular.
  - `[false]` `[reject]` (intent) Pills, action tooltips and the widgetbook case are additions — DS `ZS_UNTRACKED` defines the pills and the action tooltips.
  - `[false]` `[reject]` (intent) Explicit `newRemote` keeps its refusal — there `--bookmark` itself refuses (allow_new false); item 1 covers rows whose only refusal is the mode's new-remote skip.
  - `[false]` `[reject]` (intent) The extra rule's mirroring cannot be seen in the diff — it is done at the spec's commit.

### 2026-11-29 — Review pass (follow-up)
- verdicts: 36 findings — high 0, medium 7, low 15, false 13, maybe-false 1
- findings:
  - `[medium]` `[defer]` (blind) Tracking on one remote makes `--bookmark` refuse the new remote ref on another (allow_new = !has_tracked_remote), after the track — carried: logged deferral, code unchanged.
  - `[medium]` `[defer]` (blind) Untracked local-ahead rows skip the commit checks (no `validator.validate` on `refused_update`'s forward move) — carried: the logged "tracking before a commit check" deferral.
  - `[false]` `[reject]` (blind) Ticking an equal row presents a push that sends nothing — carried: item 4 says equal ticks and is tracked first.
  - `[medium]` `[patch]` (blind) A remote whose only to-track row is equal is kept out of `emptyRemotes`, though the push sends it nothing (and that note warns the push is then not recorded) — grouped with the edge row below; patched: `emptyRemotes` counts only local-ahead tracks; model tests for both classes.
  - `[low]` `[reject]` (blind) One operation per track instead of one per kind; a second-track failure is untested — one operation per line is the intent's ("one `jj bookmark track` … operation per line"); a second-track failure runs the same `tracked > 0` re-plan branch the push-after-track failure test covers.
  - `[low]` `[patch]` (blind) The bulk chips' command leaves out `--remote` while the footer has it — patched: the chip builds `PushRequest(remotes: model.request.remotes, mode: …)`; widget test with two remotes.
  - `[false]` `[reject]` (blind) Rows bare mode does not send lost every explanation — the matrix asks for no refusal, help or "skipped" pill on a new bookmark; untracked rows in a bulk mode render like every unsent row (`refOn` fallback, no pill).
  - `[low]` `[reject]` (blind) `rename` drops jj's warnings — carried: logged reject (rename popover gaps).
  - `[low]` `[reject]` (blind) No Rust test for tag classification or two remotes in the bridge — `refused_update` is the same code for both ref kinds; a tag fixture adds setup for an unlikely regression.
  - `[false]` `[reject]` (blind) Escape in the rename popover reaches the sheet's `model.cancel` — the popover's `FocusScope.onKeyEvent` handles Escape and returns `handled` (`graph_ref_popover.dart:181`, `:249`), so it never bubbles to the sheet's `CallbackShortcuts`.
  - `[false]` `[reject]` (blind) The model's rename test renames a remote-ahead row the UI never offers rename for — `PushSheetModel.rename` does not depend on the class; no caller diverges.
  - `[low]` `[patch]` (blind) The widgetbook's custom-mode plan drops `main`, so the catalogue's check disagrees with its footer — patched: the custom plan returns the named `main` and `fresh`.
  - `[false]` `[reject]` (blind) Remotes joined by " / " vs ", " in `pushSheetEmptyRemotes` — carried: the tooltip copy is the DS's; the empty-remotes note is older code.
  - `[false]` `[reject]` (blind) "between origin / upstream and @" reads as one range — carried: DS wording.
  - `[false]` `[reject]` (blind) "push @ as a new one" while tags are offered — DS `PushDialog.jsx:234` wording verbatim.
  - `[low]` `[patch]` (blind) The `@pushFixRenameTooltip` description ends in "Rename mine…." — patched: "Tooltip of the Rename mine… chip."; `flutter gen-l10n`.
  - `[medium]` `[defer]` (edge) Untracked-equal/ahead on one remote, new on the other: the track flips allow_new — carried: logged deferral.
  - `[low]` `[reject]` (edge) A rename confirmed while the sheet is busy is dropped — carried: logged reject.
  - `[medium]` `[patch]` (edge) `emptyRemotes` leaves out a remote whose only to-track row is equal — patched with the blind row above.
  - `[medium]` `[defer]` (edge) `signPlan` under-reports with a local-ahead to-track row — carried: part of the logged trimmed-check deferral.
  - `[medium]` `[defer]` (edge) A local-ahead row's private/conflicted/undescribed commit is not validated — carried: logged deferral.
  - `[low]` `[reject]` (edge) An unsent equal/local-ahead row in a bulk mode has no pill and may read as pushed — the checkbox is unticked, and every unsent row (custom mode's `refOn` fallback) renders the same; a new pill state is a design change, not a direct correction.
  - `[low]` `[reject]` (edge) With no rows and no tickable change the empty text still says "Tick a bookmark" — needs a new string variant and branch for a repository with nothing to tick; unlikely.
  - `[false]` `[reject]` (edge) An unsent new remote ref lost its "skipped" pill — the matrix requires no "skipped" pill for a new bookmark.
  - `[low]` `[patch]` (verification-gap) The empty text's no-change branch has no test — patched: widget test with a refused change row asserts "Nothing to push. Tick a bookmark.".
  - `[low]` `[patch]` (verification-gap) "Bring it in"'s two tooltip messages are never asserted — patched: the blocked-row test asserts both messages with their commands.
  - `[low]` `[patch]` (intent) The local-ahead "move forward" remote line is not asserted on the sheet (custom mode reads it from the bare plan) — patched: the track widget test asserts it in the ahead row after ticking.
  - `[low]` `[patch]` (intent) The nothing-ticked variants are untested — grouped with the verification-gap row above; patched there.
  - `[false]` `[reject]` (intent) The track/push error note is not widget-tested — `push-error` is the sheet's existing note, widget-tested at `push_sheet_test.dart:368`; the model tests pin the new paths into it.
  - `[false]` `[reject]` (intent) The trimmed check vs "no change to jj's dry-run checks" — carried: logged false (jj's checks untouched; the trim is deferred).
  - `[false]` `[reject]` (intent) The Rename chip's command shows "…" — DS `PushDialog.jsx:36` shows `jj bookmark rename <name> …`; the popover shows the real command.
  - `[low]` `[reject]` (intent) Bulk modes show no explanation for classified untracked rows — same as the edge pill row: unsent rows render alike; the intent is silent.
  - `[low]` `[reject]` (intent) Tag classification untested in Rust — grouped with the blind Rust-test row; same reason.
  - `[false]` `[reject]` (intent) Bulk-chip `cmd` now the full command and " / " separator — the spec's task and the DS name `jj git push[ --tracked|--all|--deleted]`; the `--remote` gap is patched with the blind row.
  - `[false]` `[reject]` (intent) The bridge reports before/after for local ahead where jj's dry run does not — the matrix asks for "move forward from … to …"; what is pushed is unchanged.
  - `[maybe-false]` `[defer]` (intent) Undo leaving the separate track operations is untested — carried: the logged real-op witnesses deferral.

## Design Notes

- **Why the check skips to-track names:** a dry run cannot simulate a `jj bookmark track` without a non-CLI flag on `GitPushArgs`, which the bridge must not grow. The to-track rows are covered by the bridge's ancestry class (the push after tracking is a forward move or nothing); a commit the real push refuses still comes back as the push's error. Comment it in code as a `shortcut:` line.
- **Explicit `newRemote`** (the bookmark is tracked on another remote, so `--bookmark` refuses it) keeps today's refused line and Track: there ticking really cannot push.
- **One track per line:** the footer shows one `jj … track` line per symbol (DS `PushDialog.command`), and the model runs exactly those calls, so what is shown is what runs.

## Verification

**Commands:**
- `cargo test -p zanshin-jj --test it push::` -- expected: pass, incl. the ancestry test
- `cargo test -p zanshin-jj --lib push` and `cargo test -p zanshin-ffi push` -- expected: pass
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`; `cargo fmt --all --check` -- expected: clean
- `cargo make codegen` -- expected: generated files committed, no further diff
- `cargo test -p zanshin-parity --test oracle` -- expected: pass (push planning touched)
- `(cd packages/zanshin_core && flutter test test/ffi/push_test.dart)`; `cargo make --allow-private test-core-analyze` -- expected: pass
- `(cd app && flutter test test/features/sync test/architecture)`; `cargo make --allow-private test-dart-analyze`; `dart format --set-exit-if-changed` on touched Dart files -- expected: pass

**Manual checks (if no CLI):**
- Real app with a bare remote: a new bookmark pushes without a Track step; a same-name bookmark pushed by another clone shows the diverged note (left to the loop's final check / Ralph).

**Verification notes (this run; gate rule: no full gate):**
- `cargo test -p zanshin-jj --test it push::` — 35 passed (before and after the review patches).
- `cargo test -p zanshin-jj --test it api_stability::` — 46 passed.
- `cargo test -p zanshin-jj --lib push` — 9 passed; `cargo test -p zanshin-ffi push` — passed (5 + 17).
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings` — clean; `cargo fmt --all --check` — clean.
- `cargo make codegen` — a second run produced no further diff; the two regenerated flatc files are committed.
- `cargo test -p zanshin-parity --test oracle` — 573 passed (run before the review patches, which touched no `src/` of `zanshin-jj`).
- `packages/zanshin_core`: `flutter test test/ffi/push_test.dart` — passed; `cargo make --allow-private test-core-analyze` — 0 findings in new code.
- `app`: `flutter test test/features/sync test/architecture test/l10n` — 131 passed after the patches; `flutter test test/widgetbook` — 520 passed; `cargo make --allow-private test-dart-analyze` — 0 findings in new code; `dart format --set-exit-if-changed` on the touched Dart files — no change.
- Not run: the full gate and the coverage ratchet (loop rule), the catalogue / real-app checks.

**Verification notes (follow-up review pass, 2026-11-29; gate rule: no full gate):** the patches touch only `app` (Dart), so no Rust, FFI, codegen or parity check applies.
- `app`: `flutter test test/features/sync test/architecture test/l10n` — 134 passed (1 skipped, pre-existing); `flutter test test/widgetbook` — 520 passed.
- `cargo make --allow-private test-dart-analyze` — first run 2 findings (`prefer_moving_to_variable` in the widgetbook patch), fixed; second run 0 findings in new code.
- `dart format --set-exit-if-changed` on the five touched Dart files — no change.
- `flutter gen-l10n` after the ARB description edit — regenerated `app_localizations.dart` (doc comment only).
- Not run: the full gate and the coverage ratchet (loop rule), the real-app checks.

## Auto Run Result

Status: done

**Summary.** The bridge classifies an untracked same-name remote ref by ancestry (`PushUntracked`: equal, local ahead, remote ahead, diverged; a local-ahead row also reports its forward move) and carries it over the wire. The Push sheet no longer shows jj's new-remote skip or a Track chip for a new bookmark; equal and local-ahead untracked rows tick and Push tracks them first (one `jj bookmark track` / `jj tag track` line each, above the push line, only in the custom selection); remote-ahead and diverged rows are blocked with a note, a "behind"/"diverged" pill, "Bring it in" and, for a diverged bookmark, "Rename mine…" (the 11.31 name popover). The bulk chips' tooltips say what they pick, then the command; "Nothing to push. Tick a bookmark, or push @ as a new one." replaces "Nothing changed.".

**Files changed.**
- `crates/zanshin-jj/src/push.rs`, `lib.rs` — `PushUntracked`, `refused_update`, `PushRef.untracked`.
- `crates/zanshin-jj/tests/it/push.rs`, `api_stability.rs` — the four ancestry cases (`--all` and `--bookmark`), the conflicted case, the API surface.
- `schemas/envelope.fbs`, `crates/zanshin-ffi/src/envelope_generated.rs`, `packages/zanshin_core/lib/src/ffi/envelope_zanshin.ffi_generated.dart` — the wire enum and field.
- `crates/zanshin-ffi/src/push.rs` — the mapping and its tests.
- `packages/zanshin_core/lib/src/ffi/push.dart`, `zanshin_core.dart`, `test/ffi/push_test.dart` — decode, export, test.
- `app/lib/src/features/sync/remote_sync.dart` — `trackTags`, `rename`.
- `app/lib/src/features/sync/push_sheet_model.dart` — untracked classes, blocks, tracks, the trimmed check, track-then-push, re-plan after a partial failure.
- `app/lib/src/features/sync/push_sheet.dart` — tooltips, blocked rows, Rename popover, footer track lines, empty text.
- `app/lib/l10n/app_en.arb` (+ generated localizations) — the strings.
- `app/test/features/sync/push_sheet_model_test.dart`, `push_sheet_test.dart`, `app/test/helpers/fake_remote_sync.dart`, `app/widgetbook/folders/sync.dart` — tests, fake, catalogue use case.

**Review.** 30 findings: patched 3 medium entries (bulk-mode tracks / skipped check, `emptyRemotes` with to-track rows, re-plan after a partial failure) and 4 low entries (empty text with an untickable change row, default-revset tooltip test, two-remote track tests, `classify_explicit` class test); deferred 3 (tracking before a commit check the real push may refuse, a to-track row new on another remote, the real-op witnesses); rejected the rest with the reasons in the triage log.

**Follow-up review recommended: true** (3 medium entries patched, first pass). The unverified risk: the multi-remote track logic and the re-plan after a track ran and the push failed are pinned only by fake-based model tests; a real two-remote push with a to-track row has not run.

**Residual risks.** The sheet's check leaves to-track rows out (documented shortcut), so their commit checks and their sign-on-push commits are seen only at the real push. "Rename mine…"'s tooltip shows `jj bookmark rename <name> …` with "…" for the new name, as the DS does. The rename popover has no "on ‹id›" line (no commits reported for a diverged row). Visual and real-app checks remain for the loop's end or Ralph.

### Follow-up review pass (2026-11-29)

**Summary.** A fresh four-layer review of the finished change. Fixed: `emptyRemotes` now names a remote whose only to-track row is equal (the push sends it nothing); the bulk chips' tooltip command carries the chosen `--remote` flags like the footer; the widgetbook's custom plan returns the named `main`; the `@pushFixRenameTooltip` description. Added tests for the empty text without a tickable change, both "Bring it in" tooltip messages, the local-ahead "move forward" line on the sheet and the chip command with two remotes.

**Files changed.**
- `app/lib/src/features/sync/push_sheet_model.dart` — `emptyRemotes` counts only local-ahead tracks.
- `app/lib/src/features/sync/push_sheet.dart` — `_BulkChip`'s command with the chosen remotes.
- `app/widgetbook/folders/sync.dart` — the untracked demo's custom-mode plan.
- `app/lib/l10n/app_en.arb`, `app/lib/l10n/app_localizations.dart` — the rename tooltip's description.
- `app/test/features/sync/push_sheet_model_test.dart`, `push_sheet_test.dart` — the new and extended tests.

**Review.** 36 findings (high 0, medium 7, low 15, false 13, maybe-false 1). Patched: 1 medium entry (equal-only remote left out of `emptyRemotes`) and 6 low entries (chip `--remote`, widgetbook plan, ARB description, empty-text test, "Bring it in" message test, local-ahead line test). Deferred: nothing new; 5 carried rows keep their earlier deferrals (multi-remote track, commit checks and sign plan of to-track rows, real-op witnesses). Rejected: the 13 `false` rows and 6 low rows with the reasons in the triage log.

**Follow-up review recommended: false** (follow-up pass; patched high 0, medium 1, low 6 — no `high` patched, so the work has converged).

**Residual risks.** Unchanged from the first pass: the deferred to-track corner cases and the real-app witnesses remain for the loop's final check or Ralph.
