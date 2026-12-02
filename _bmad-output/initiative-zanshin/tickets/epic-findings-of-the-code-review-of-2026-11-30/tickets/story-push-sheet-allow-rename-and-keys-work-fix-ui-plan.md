---
title: 'Push sheet — Allow, rename and keys work'
type: bugfix
ticket: '18'
created: '2026-12-02'
status: done
baseline_revision: 'aaf98f06d6ffa3bf1ed5170a4771a0cbc60238ae'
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
  - '{project-root}/_bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md'
  - '{project-root}/.claude/skills/design-artifacts/SKILL.md'
warnings: [oversized]
deferred:
  - summary: >-
      DS publish (design-artifacts A, then B for canvas 6sAzL5mDcVpWXevbTcempu): refused by the permission classifier. The repo edits stay (PushDialog.jsx, _ds_bundle.js, PushDialog.prompt.md, both push cards, readme Sync line); the built tree is ready from build_ds.py. The published bundle.js would also carry 14.3's unpublished ConfirmDialog code, so publish together with its README, index.d.ts and the Window card.
    resolved: >-
      2026-12-02 — done: published to the DS artifact (version 67) and the design canvas, with 14.3 and 14.20.
  - summary: >-
      Visual check in the running app (push a change without a description from the sheet against a local bare remote): not done. The app opens a project only through the Projects window's native folder picker, which Marionette cannot drive, and the run is unattended. The catalogue check (sync/push-sheet/git-switcher: Allow off, on, taken back) was done and matches the DS card.
    resolved: >-
      2026-12-02 — done (Claude, Computer Use for the picker): Allow frees the checkbox and adds
      --allow-empty-description, a second tap takes it back, ↩ after a pointer tick pushed feat to a local bare remote.
  - summary: >-
      14.24 (stand-in conformance): ralph() in push_sheet_test.dart and _gitSwitcherPlan in widgetbook/folders/sync.dart keep main@origin untracked without an ancestry class (the shape of a target that is not a single commit); the bridge sends a class when both targets are single commits. Kept because the Track fix-it test needs the unclassified shape.
    resolved: >-
      2026-12-02 — handed on: noted on 14.24 (stand-in conformance).
  - summary: >-
      With keyboard focus on a row checkbox or a chip of the push sheet, Return toggles that control instead of pushing; question for Ralph whether Zs checkboxes and chips should leave Return to the sheet's default button (macOS convention), which criterion 4's literal "focus on any of its controls" would need.
    evidence: |-
      ZsControlCore treats enter, numpadEnter and space as activation keys for every control (packages/zanshin_ui/lib/src/controls/zs_control_core.dart:223-224) and handles the key before the sheet's CallbackShortcuts see it. Pre-existing app-wide behaviour, not caused by this change; the pointer-tick case the ticket's witness hint names (a tap never takes focus) is fixed and witnessed.
    location: >-
      packages/zanshin_ui/lib/src/controls/zs_control_core.dart:223
    severity: medium
    resolved: >-
      2026-12-02 — handed on: Story 14.27 (the macOS rule; decided by Ralph).
---

<intent-contract>

## Intent

**Problem:** In the push sheet an Allow chip never enables the checkbox it frees (D16) and cannot be taken back; "Rename mine…" cannot be confirmed with its proposed name (D17); ↩ and Esc stop working once focus leaves Push (D18); chips look active while a fix-it runs (D19); a rename confirmed during a re-plan is dropped (D20); the rename popover keeps the first row's text (D21); an action line's tone comes from the start of jj's text (report §10.7).

**Approach:** Reproduce each finding with a widget test first (a model test only where the defect is in the model), then fix it in `push_sheet.dart` / `push_sheet_model.dart` / `graph_name_sheet.dart`; carry a typed action kind from `zanshin-jj` through the FFI to the sheet; update the DS card of the push sheet (decision 14.n).

## Boundaries & Constraints

**Always:** Witness rule: every behaviour change gets a test seen failing without the change (TDD), at the level of the defect — widget tests tap or type into the control and read the control (semantics `isEnabled`, the chip's `on`, the footer command), never the model alone. A stand-in a witness leans on follows the bridge's shape: fix `FakeRemoteSync`'s `pushRef()` and the fixtures it feeds (see Design Notes). What a push, a fetch fix-it or a rename sends to jj once chosen stays unchanged apart from the fixes. Gate rule of this run: no `cargo make test` / `test-full` / `coverage`; only the targeted checks in Verification. Code comments name no story, epic or finding id.

**Never:** Split `push_sheet.dart` (14.13). A Fetch chip in the done state for a lease failure (§10.7 design question). The stand-in conformance test suite (14.24) — only the fixtures named here. New l10n strings unless a change cannot do without one.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Allow frees a ref row | bare plan: `wip` skipped, rejection no description; tap its inline Allow, then its checkbox | checkbox on and enabled (semantics); command `jj git push --bookmark main --bookmark wip --allow-empty-description` (custom mode with the ticks) | — |
| Allow frees the change row | @ without description; tap the change row's Allow, then `push-change-check` | change on; command carries `--change @ … --allow-empty-description` | — |
| Allow taken back | after the two cases above, tap the same chip again (it shows `on`) | chip off; refusal text back in every row; the freed checkboxes off and disabled with their reason; flag gone from the command | — |
| Reason only while disabled | refused row / change row, not allowed | `disabledReason` = refusal; once enabled, none | — |
| Rename with the proposal | diverged `fix`; open "Rename mine…", ↩ without typing | `rename fix fix-2` runs, sheet re-plans | jj's refusal shows on the row (existing fix-error line) |
| ↩ after a pointer tick | tick a row with the pointer, check finishes, ↩ | one real push; Push holds focus again | — |
| Esc on an empty plan / in the name field | nothing to push, or focus in the change name field | sheet closes | not while pushing (unchanged) |
| Fix-it running | Track held (`trackGate`) | remote chips, mode chips, Allow chips, change checkbox disabled (semantics) | — |
| Rename during a re-plan | dry runs held (`dryRunGate`), `replan()` in flight, confirm rename | `rename fix fix-2` logged and the sheet re-plans afterwards | a failed rename shows on its row |
| Popover reopened while fading | cancel popover of `fix`, open it for `feat` before its exit ends | field and command show `feat-2` | — |
| Action tone | row with `actionKind: add` and reworded action text | text in the `add` tone; forward quiet; backward/sideways/delete warn | null kind → dim (as a null action today) |

</intent-contract>

## Code Map

- `app/lib/src/features/sync/push_sheet.dart` -- the sheet. `_PushSheetState.build` (FocusScope at :80 wraps CallbackShortcuts — D18); `_RenameOverlay` (:115 GraphNameSheet, no key — D21; `initialText` on the request = D17); `_RenamePopover.confirm`; `_RemoteChip` :328, `_BulkChip` :580, `_AllowChip` :1040, `_ChangeRow` :1060 check only the phase (D19); `_Row` :601-623 and `_ChangeRow` :1077-1083 always pass `disabledReason` (D16; `ZsControlCore` disables and wraps in `IgnorePointer` whenever a reason is set, `packages/zanshin_ui/lib/src/controls/zs_control_core.dart:217,457`); `_inlineAllow` :1002 and `_Rejection` :966-998 drop a chip once allowed; `_actionTone` :1553 reads the text.
- `app/lib/src/features/sync/push_sheet_model.dart` -- `setAllow` :441, `_fix` :697 (refuses while `_busy`, i.e. during a re-plan — D20), `_busy` :226, `tickable`, `sent`, `changeTickable`.
- `app/lib/src/features/graph/graph_name_sheet.dart` + `graph_card_menu.dart` (`GraphNameRequest` :116) -- `_NameSheetController.unchanged` blocks confirm while the text equals `request.initialText`.
- `packages/zanshin_ui/lib/src/controls/zs_control_core.dart` -- read only: taps never take focus; ↩/space activate the focused control; `IgnorePointer` + `ExcludeFocus` under a reason.
- `crates/zanshin-jj/src/push.rs` -- `PushRef` (:278 `action`), `render_row` :2133 computes forward/backward/sideways/add/delete; add the typed kind beside `action`. `crates/zanshin-jj/src/lib.rs` re-exports; `tests/it/api_stability.rs` lists the public API.
- `schemas/envelope.fbs` :2535 `table PushRef`; `crates/zanshin-ffi/src/push.rs` (mapping like `untracked_of` :120, row built ~:212, unit test ~:456); generated `crates/zanshin-ffi/src/envelope_generated.rs`, `packages/zanshin_core/lib/src/ffi/envelope_zanshin.ffi_generated.dart` via `cargo make codegen`.
- `packages/zanshin_core/lib/src/ffi/git_push_result.dart` -- Dart `PushRef` (:301) and its reader (:585); export from `zanshin_core.dart`; `test/ffi/push_test.dart`.
- `app/test/helpers/fake_remote_sync.dart` -- `pushRef()`, `dryRunGate`, `trackGate`, `renameError` already exist.
- `app/test/features/sync/push_sheet_test.dart` (`checkbox()` helper :898 measures "enabled" as `onChanged != null`; rename test :1012 types another name first; `cases` :712 and `ralph()` :481 fixtures), `push_sheet_model_test.dart`.
- `app/widgetbook/folders/sync.dart` -- catalogue use cases of the sheet; its `PushRef` builder (:96) and actions.
- DS: `_bmad-output/implementation-artifacts/design_system/components/push/PushDialog.jsx` (`allowChip` :116 always `on={false}`, `rf.open` drives the chips :121, :208, :219-222), `PushDialog.prompt.md`, `push.card.html`, `push-paper.card.html`, `_ds_bundle.js` (hand-rewritten block, skill § E), `readme.md` Sync section.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/sync/push_sheet_test.dart`, `app/test/helpers/fake_remote_sync.dart` -- write the witnesses first and run them red: Allow ref row and change row (tap chip, tap checkbox, read semantics + command), take-back, reason-only-while-disabled, ↩ after a pointer tick with focus back on Push, Esc on an empty plan and from the name field, D19 controls disabled while a held Track runs, D20 rename during a held re-plan, D21 reopen while fading (two diverged bookmarks), D17 ↩ without typing, action tones by kind with reworded text. Fix the `checkbox()` helper to read enabled from semantics (or `onChanged != null && disabledReason == null`). Fix the stand-ins (Design Notes).
- [x] `app/lib/src/features/sync/push_sheet_model.dart` -- `bool get ready` (= not busy) for the sheet; `setAllow(flag, false)` drops custom ticks that are no longer tickable and unticks the change when it is no longer tickable; `_fix` runs while a re-plan is in flight (refuse only while pushing, done, or another fix runs).
- [x] `app/lib/src/features/sync/push_sheet.dart` -- D16 reason only when the checkbox is not open (Design Notes); Allow chips stay with `on:` and toggle; every chip/checkbox uses `model.ready`; CallbackShortcuts above the FocusScope (keep OverlayPortal outermost so the popover's own Esc stays its own); Push re-takes focus when it turns enabled while the sheet's scope itself holds primary focus (never across windows); `GraphNameSheet` keyed by the row; the request marks its text as a proposal; tone from `ref.actionKind`.
- [x] `app/lib/src/features/graph/graph_card_menu.dart`, `graph_name_sheet.dart` -- `GraphNameRequest.proposed` (default false): the start text stays fully selected and confirmable as it stands; existing Rename… keeps refusing its old name. Test in the graph name sheet's test file.
- [x] `crates/zanshin-jj/src/push.rs`, `lib.rs`, `tests/it/push.rs`, `tests/it/api_stability.rs` -- `PushActionKind { Add, Forward, Backward, Sideways, Delete }`, `PushRef.action_kind: Option<…>` set in `render_row` with `action`; real-worker tests assert the kind for every arm (add, forward, backward, sideways, delete).
- [x] `schemas/envelope.fbs`, `crates/zanshin-ffi/src/push.rs`, `crates/zanshin-ffi/tests/it/push_ffi.rs` -- `enum PushActionKind : ubyte { None = 0, … }`, field `action_kind` appended to `table PushRef`; map every arm; `cargo make codegen`, commit the generated files.
- [x] `packages/zanshin_core/lib/src/ffi/git_push_result.dart`, `zanshin_core.dart`, `test/ffi/push_test.dart` -- `PushActionKind? actionKind` read from the buffer (None → null); test it.
- [x] `app/widgetbook/folders/sync.dart` -- give its rows the kind matching their action text.
- [ ] DS (`design-artifacts` § C, E, then A and B) -- `PushDialog.jsx` Allow chips stay, show `on`, second tap takes back (chip layout from all allowable reasons, not the open ones); rewrite its block in `_ds_bundle.js`; `PushDialog.prompt.md` sentence on take-back; a card cell (Night and Paper) showing an Allow in its on state; readme Sync line; publish A and B. If the publish is refused, keep the repo edits and record it in `deferred:`.
- [ ] Visual check (project-context.md, UI tooling) -- catalogue: the push sheet use cases with the change row's Allow off and on, compared with the DS card; running app via Marionette: push a change without a description from the sheet (scratch repo with a local bare git remote, never the network). What cannot be done goes to `deferred:` with the reason.

**Acceptance Criteria:**
- Given a change refused for no description, when the user taps Allow and then the change checkbox, then the change is on and the command carries `--allow-empty-description`; a ref or change checkbox shows its refusal reason only while disabled.
- Given a tapped Allow (chip in its on state), when tapped again, then in every row the refusal returns, a checkbox only the Allow freed turns off and is disabled, and the flag leaves the command; the DS card shows the on state and the second tap.
- Given "Rename mine…" opened on a diverged row, when ↩ is pressed without typing, then `jj bookmark rename fix fix-2` runs.
- Given any control of the sheet focused (a row ticked with the pointer), when the check finished and ↩ is pressed, then the push runs; Esc closes the sheet from any control and on an empty plan; Push takes focus when it turns enabled while no control has focus.
- Given a fix-it running or the plan not ready, when the sheet is shown, then remote chips, mode chips, Allow and the change checkbox are disabled.
- Given a re-plan in flight, when a rename is confirmed, then it runs or shows as failed.
- Given the rename popover fading out for one row, when opened for another, then it shows that row's proposed name.
- Given a reworded action line, when it is shown, then its tone follows its typed kind, and every action line of today keeps its tone.

## Implementation Notes

- **Allow on a ref row in a bulk mode.** In the bare plan an allowed rejection makes the row sent (`sent()` counts it: the bare push with the flag pushes it), so after Allow `wip` is already on and enabled, and the command is `jj git push --allow-empty-description`. The matrix's "tap Allow, then its checkbox" therefore reads as: Allow → on and enabled; first tap → custom without `wip`; second tap → `jj git push --bookmark main --bookmark wip --allow-empty-description`. The witness walks exactly that.
- **D20.** `_fix` now refuses only while pushing, after a push (done) or while another fix-it runs; a re-plan in flight no longer refuses it, because the fix-it's own `_replan` takes a newer serial and supersedes the one in flight. The popover cannot be confirmed while pushing or done in practice (its chip is off then).
- **D18.** The keys sit above the sheet's `FocusScope` (now with its own node, "Push sheet"); the `OverlayPortal` stays outermost so the rename popover keeps its own Esc. When Push turns enabled and the sheet's scope itself holds primary focus (a disabled Push gave it up), Push takes focus back after the frame; a control, a field or another window that holds focus keeps it.
- **Action tone.** `PushActionKind` (`zanshin-jj`) → `enum PushActionKind : ubyte { None, Add, Forward, Backward, Sideways, Delete }` appended as `action_kind` to `table PushRef` → Dart `PushRef.actionKind`. The sheet's tone reads only the kind: add green, forward quiet, backward / sideways / delete warn, null dim.
- **Shared ready.** `PushSheetModel.ready` (= not busy) drives the remote, mode, Allow, fix-it and action chips and both kinds of checkbox. The change row's name field keeps its phase check.
- **Stand-ins.** `pushRef()` takes `actionKind` (default forward with the default action); every fixture with another action text names its kind; the conflicted and unclassified untracked rows of `cases` and the conflicted row of the fetch test carry the `explicitRefusal` the bridge sends with them. The catalogue's `_ref` builder does the same (`_fresh` shared by two plans to keep `_gitSwitcherPlan` under the function length limit).

### Witnesses

Seen failing before the change (the assertion each failed on):

- `Allow frees a ref row: …` — `StateError` in `chipOn` (the inline chip was gone once allowed).
- `Allow frees the change row: …` — expected `(enabled: true, reason: null, value: false)`, actual `enabled: false` with the rejection as reason.
- `a second tap on Allow takes it back: …` — `StateError` in `chipOn` (chip gone); with the sheet fixed but `setAllow` unchanged: expected the change checkbox off and disabled, actual `(enabled: true, reason: null, value: true)`.
- `a row ticked with the pointer: once the check passed, Push holds focus again and ↩ pushes` — expected primary focus `'Push'`, actual the sheet's scope (no label).
- `Esc closes the window with nothing to push, while Push is off and the sheet itself holds focus` (push_window_test.dart) — expected `closed: ['push']`, actual `[]`.
- `while a fix-it runs the remote, mode and Allow chips and the change checkbox are off` — the remote chip still had `isEnabled`.
- `a rename confirmed while the sheet re-plans runs, and the sheet re-plans after it` — the log did not contain `rename fix mine`.
- `Rename mine… confirms its proposed name with ↩` — the log did not contain `rename fix fix-2`.
- `the rename popover reopened for another row while it fades shows that row's name` — expected `feat-2`, actual `fix-2`.
- `an action line's tone follows its kind, not its words` — `created at …` (kind add) drew in the warn colour, not add.
- `a proposed start text confirms as it stands` (graph_name_sheet_test.dart) — expected `['fix-2']`, actual `[]`.
- `two reasons: a long Allow chip stays and shows on, a second tap takes it back` — with the long-chip Wrap built from the open flags only: expected exactly one `push-allow-emptyDescription`, found 0.
- `a name typed while the check runs keeps focus in the name field, and ↩ there does not push` — with `scope.hasPrimaryFocus` dropped from the post-frame condition: expected primary focus `'Push bookmark name'`, actual `'Push'`.
- `Esc closes the sheet from the name field` passed before the change too: the field sits inside the scope, below the old shortcuts. It stays as a regression check, not a witness.
- Rust / FFI / Dart bridge: `add_backward_and_sideways_moves_carry_their_kind`, the `action_kind` asserts in `push.rs` / `push_ffi.rs` / `push_test.dart` and `push_action_kind_resolves` need the new field and type to compile.

### Verification run

`flutter test test/features/sync/ test/features/graph/` (1534 pass), `test-dart-analyze` and `test-core-analyze` (0 findings), `dart format --set-exit-if-changed` (0 changed), `dart test test/ffi/push_test.dart`, `cargo test -p zanshin-jj --test it push::` (44) and `api_stability::` (47), `cargo test -p zanshin-ffi --lib push` and `--test it push_ffi::`, `cargo check --workspace --all-targets`, clippy on both crates, `cargo fmt --all --check`, `cargo make codegen` with no drift after it. Catalogue (`sync/push-sheet/git-switcher`): the change row's Allow off → on (checkbox ticks, command `jj git push --change @ --allow-empty-description`) → taken back (refusal back, checkbox off and disabled, Push off), as the DS card's new *Allowed* cell does.

## Plan Change Log

## Review Triage Log

### 2026-12-02 — Review pass
- verdicts: 34 findings — high 0, medium 6, low 23, false 5, maybe-false 0 (the intent audit's nine divergences logged as findings)
- findings:
  - Blind Hunter
    - `[low]` `[patch]` `setAllow(false)` unticks every untickable custom row, not only the ones the flag freed — removeWhere narrowed to rows whose rejection needs the flag (change row likewise).
    - `[low]` `[reject]` the model changes have no model-level tests — the widget witnesses exercise `ready`, the take-back pruning and `_fix` at the defect's level, which project-context.md asks for; `_fix`'s refusals while pushing/done/fixing are unchanged behaviour.
    - `[low]` `[reject]` DS card and app disagree on re-allow (the card re-ticks, the app leaves the tick off) — a demo-card nuance nobody meets in the app; aligning the card needs selection plumbing in PushDialog.jsx and the bundle, more than a direct correction.
    - `[low]` `[reject]` the failed-rename-during-re-plan path is untested — the failure path is `_fix`'s existing error handling (unchanged), shown on the row by the existing fix-error line.
    - `[medium]` `[patch]` `followPush`'s guard (never steal focus from a field) is untested — same root as the verification-gap finding below; test added.
    - `[low]` `[reject]` the change name field keeps the phase-only gate while a fix-it runs — the intent's criterion 5 lists chips and the change checkbox only; typing still takes effect, so the field does not "look active and do nothing"; the plan kept it on purpose.
    - `[low]` `[patch]` `action_kind` docs ambiguous; Dart members lack the ancestry meaning — docs reworded.
    - `[low]` `[patch]` `api_stability.rs` fixture pairs `action: None` with a kind — set to `None`.
    - `[low]` `[patch]` stale `push.rs:1057-1085` reference in the `PushRef::action` doc — points at v0.47.1 lines like the new enum.
    - `[low]` `[patch]` the fake's `actionKind` defaults to forward even with a null action — the stand-in now pairs a null action with a null kind.
    - `[low]` `[patch]` readme Sync line omits "not yet published" — appended.
    - `[low]` `[patch]` DS and visual-check tasks ticked though partly not done; Verification named `test-app-analyze` — both tasks unticked (named under residual risks), command renamed to `test-dart-analyze`.
    - `[low]` `[reject]` the on-state Allow chip does not announce that a tap takes it back — a toggle chip's on state is the platform idiom (VoiceOver reads it as selected); new wording is a design question, not a defect.
    - `[medium]` `[patch]` the long Allow chips under several reasons are never tapped — same root as the verification-gap finding below; test added.
    - `[low]` `[patch]` PushDialog.prompt.md sentence repeats itself — replaced with one sentence.
  - Edge Case Hunter
    - `[low]` `[reject]` DS chip toggles in the done/pushing state — pre-existing in the card (open chips were togglable there before), a demo card only.
    - `[low]` `[reject]` DS re-allow re-ticks — grouped with the Blind Hunter's re-allow finding; same reason.
    - `[low]` `[reject]` popover reopened for the same row while fading keeps the typed text — needs a reopen within the exit animation on the same row, and the fix adds an open counter; criterion 7 is about another row.
    - `[false]` `[reject]` a rename confirmed during a re-plan runs for a row the new plan dropped — the user chose that rename; it runs as `jj bookmark rename`, and jj's refusal shows on the row as for any fix-it.
    - `[low]` `[reject]` an in-flight re-plan finishing during a fix-it starts a dry run — `_checkSerial` discards its result once the fix-it's own re-plan rechecks; the worker serializes the calls; no visible effect.
    - `[false]` `[reject]` a rejection with empty `reasonKinds` lays out an empty Wrap — the bridge builds a rejection only with at least one reason (`Rejected` in zanshin-jj/src/push.rs).
    - `[medium]` `[defer]` with keyboard focus on a checkbox or chip, ↩ toggles that control instead of pushing — pre-existing ZsControlCore behaviour app-wide (zs_control_core.dart:223-224); recorded in `deferred:` as a question for Ralph.
  - Verification Gap
    - `[medium]` `[patch]` followPush's guard has no test (typing into the name field must keep focus, ↩ must not push) — test added, seen failing with the guard dropped.
    - `[medium]` `[patch]` long Allow chips never tapped — test added on the two-reason change row, seen failing with the Wrap reverted to the open flags.
    - `[low]` `[patch]` `setAllow(false)` over-prunes — grouped with the Blind Hunter's first finding.
  - Intent Alignment
    - `[medium]` `[defer]` R4 literal "focus on any of its controls" — grouped with the Edge Case Hunter's ↩ finding.
    - `[low]` `[defer]` R2's DS card not published — the publish was refused by the permission classifier; already in `deferred:`.
    - `[low]` `[defer]` C2 remote-untracked fixtures carry no ancestry class — already in `deferred:` for 14.24.
    - `[low]` `[defer]` running-app Marionette check not done — already in `deferred:`.
    - `[false]` `[reject]` no `## Auto Run Result` — written at finalize; the name-field Esc case that did not reproduce is recorded there.
    - `[false]` `[reject]` R3 tested through the text action, not a key event — on desktop ↩ in an EditableText reaches `onSubmitted` through that same text-input action.
    - `[low]` `[reject]` R5's "plan not ready" half has no test of its own — one getter (`ready` = not busy) serves both halves; the fix-it half is witnessed.
    - `[low]` `[reject]` R6: `_fix` is loosened for every fix-it during a re-plan — every other fix-it chip stays gated by `model.ready` in the UI, so only the rename popover reaches it.
    - `[false]` `[reject]` R8: a row with action text but no kind now draws dim — the bridge always sends a kind with an action (`render_row`), so no real row changes tone.

## Design Notes

- **D16 reason:** `final bool open = sent || tickable;` → `onChanged: ready && open ? … : null`, `disabledReason: open ? null : _disabledReason(…)`; the change row the same with `changeOn || changeTickable`. Not ready and open: disabled without a reason.
- **Allow chips:** decide the layout on all reason flags of the rejection, not the open ones: no chip when one reason has no flag (no author); one reason and inline → the short chip; otherwise a long chip per flag. Each `ZsChip(on: model.allowed.contains(flag), onChanged: ready ? (on) => model.setAllow(flag, on) : null)`. "Allowed · pushed with …" stays as it is.
- **D20:** the rename's own `_replan` supersedes the one in flight (serial), so running it during loading is safe. Pushing/done/another fix stay refused (the popover cannot be confirmed then in practice); say so in Implementation Notes.
- **Stand-ins (C2):** `pushRef()` gets `PushActionKind? actionKind` defaulting to `forward` with the default action, and every fixture with another action text gets the matching kind (`add to` → add, `delete from` → delete, null action → null). Conflicted and untracked refused rows of the fixtures get the `explicitRefusal` the bridge sends with them (`explicit_refusal()` in `zanshin-jj/src/push.rs` classifies them refused too); a remote-untracked row gets its class where the bridge sends one (`refused_update`: both targets single commits). Where a test's scenario then needs a shape the bridge never sends, keep the test and add a `deferred:` entry for 14.24.
- **Shared ready:** one getter on the model replaces the per-widget `phase == ready (&& fixing == null)` checks; the model's own `_busy` guards stay.

## Verification

**Commands:**
- `cd app && flutter test test/features/sync/ test/features/graph/` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` (the app) and `cargo make --allow-private test-core-analyze` -- expected: no finding
- `dart format --set-exit-if-changed app/lib app/test app/widgetbook packages/zanshin_core/lib packages/zanshin_core/test` -- expected: exit 0
- `cd packages/zanshin_core && dart test test/ffi/push_test.dart` -- expected: pass
- `cargo test -p zanshin-jj --test it push::` and `cargo test -p zanshin-jj --test it api_stability::` -- expected: pass
- `cargo test -p zanshin-ffi --lib push` and `cargo test -p zanshin-ffi --test it push_ffi::` -- expected: pass
- `cargo check --workspace --all-targets` and `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings` -- expected: clean
- `cargo fmt --all --check` -- expected: clean
- `cargo make codegen` then `git status` -- expected: generated files committed, no further drift

**Manual checks:**
- Under "Witnesses" in Implementation Notes: each witness test's name and the failure seen without its change (assertion line).
- Catalogue and app screenshots compared with the DS card; outcome recorded.

## Auto Run Result

Status: built

**Summary.** All findings D16–D21 and the action-tone finding reproduced (each witness red first, listed under Witnesses) and are fixed: an Allow frees its checkbox and stays as an on/off chip whose second tap takes the allow back; a checkbox shows its refusal only while disabled; "Rename mine…" confirms its proposed name; ↩ and Esc sit above the sheet's focus scope and Push takes focus back when it turns enabled while the scope holds focus; every chip and checkbox follows one `ready` rule; a rename confirmed during a re-plan runs; the rename popover is keyed by its row; the tone comes from a typed `PushActionKind` carried from `zanshin-jj` through the FFI. One part did not reproduce: Esc with focus in the change name field already closed the sheet before the change (the field sits inside the old shortcuts), so it got no fix; its test stays as a regression check.

**Files changed.**
- `app/lib/src/features/sync/push_sheet.dart` — the fixes above.
- `app/lib/src/features/sync/push_sheet_model.dart` — `ready`; take-back unticks what the flag freed; `_fix` runs during a re-plan.
- `app/lib/src/features/graph/graph_card_menu.dart`, `graph_name_sheet.dart` — `GraphNameRequest.proposed`.
- `crates/zanshin-jj/src/push.rs`, `lib.rs`; `schemas/envelope.fbs`; `crates/zanshin-ffi/src/push.rs`; generated accessors (`cargo make codegen`); `packages/zanshin_core/lib/src/ffi/git_push_result.dart`, `zanshin_core.dart` — `PushActionKind`.
- Tests: `app/test/features/sync/push_sheet_test.dart` (new group), `push_window_test.dart`, `push_sheet_model_test.dart`, new `app/test/features/graph/graph_name_sheet_test.dart`, `app/test/helpers/fake_remote_sync.dart` (stand-ins follow the bridge), `crates/zanshin-jj/tests/it/push.rs`, `api_stability.rs`, `crates/zanshin-ffi/tests/it/push_ffi.rs`, `packages/zanshin_core/test/ffi/push_test.dart`.
- `app/widgetbook/folders/sync.dart` — catalogue rows carry their kind.
- DS: `PushDialog.jsx`, `_ds_bundle.js`, `PushDialog.prompt.md`, `push.card.html`, `push-paper.card.html`, `readme.md` — Allow chips stay, show on, take back; new *Allowed* cell.

**Review.** 34 findings: 13 rows in 10 patched entries (2 medium — tests for followPush's focus guard and for the long Allow chips; 8 low — narrower take-back, docs, fixtures, readme, prompt sentence, plan ticks), 5 deferred rows (keyboard-focused control eats ↩ — medium, a question for Ralph; DS publish, running-app check, remote-untracked class for 14.24 — already listed), 16 rejected with reasons in the Review Triage Log.

**Follow-up review recommended:** false — patched entries by verdict: medium 2, low 8; both medium patches are tests that ran red without their guard and green with it, so no unverified risk remains from them.

**Verification.** `flutter test test/features/sync/ test/features/graph/` 1536 passed; `test-dart-analyze` and `test-core-analyze` 0 findings; `dart format` 0 changed; `dart test test/ffi/push_test.dart` passed; `cargo test -p zanshin-jj --test it push::` 44 and `api_stability::` 47 passed; `cargo test -p zanshin-ffi --lib push` 5 and `--test it push_ffi::` 9 passed; `cargo check --workspace --all-targets`, clippy (`-D warnings`) on both crates and `cargo fmt --all --check` clean; `cargo make codegen` without drift. Full gate and coverage not run (gate rule of this run).

**Residual risks.**
- Unfinished tasks: the DS publish (A and B) — refused by the permission classifier; the running-app Marionette check — the Projects window's native folder picker cannot be driven unattended (catalogue check done).
- Coverage of `crates/zanshin-jj/src/push.rs` and `crates/zanshin-ffi/src/push.rs` is unmeasured until the loop's final gate.
- With keyboard focus on a checkbox or chip, ↩ still toggles that control (deferred question).
