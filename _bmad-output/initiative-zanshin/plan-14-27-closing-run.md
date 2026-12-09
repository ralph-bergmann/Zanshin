---
title: 'Story 14.27 closing run: Return runs the default in the revset Configurations window and the clone form'
type: bugfix
ticket: ''
created: '2026-12-09'
status: built
baseline_revision: '31f2286c098de6723b1dea39d9d6644c3f08516e'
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
      Other gold primaries without a ZsDefaultButtonScope (settings remotes form, inspector Save/Squash, config-file page, graph error card, ref popover) still let a focused non-default button take Return.
    evidence: |-
      Pre-existing; item 1 named only the revset Configurations window and the clone form. Whether these inline forms and popovers count as a sheet or window with a default button is open.
    location: >-
      app/lib/src/features/settings/settings_remotes_group.dart:814, app/lib/src/features/graph/graph_inspector.dart, app/lib/src/features/settings/settings_config_file_page.dart:1011, app/lib/src/features/graph/graph_error_card.dart:323, app/lib/src/features/graph/graph_ref_popover.dart:370
    severity: low
  - summary: >-
      ZsDefaultButtonScope may take a Return that commits an input-method composition in a text field inside it (revset fields, clone fields).
    evidence: |-
      The scope returns handled for every unmodified Return. Settle it by typing with a composing input method (e.g. Japanese) in the running macOS app and pressing Return to commit: if the commit is lost or the default runs, it is real.
    location: >-
      packages/zanshin_ui/lib/src/controls/zs_default_button_scope.dart:49
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Problem:** Item 1 (deferred by Story 14.27): the revset Configurations window and the Projects window's clone form have a gold default (OK, Clone) but no `ZsDefaultButtonScope`, so a focused Cancel, Apply or Choose… takes Return and presses itself. Ralph's rule (2026-12-09, Story 14.27): Return runs the sheet's or window's default button wherever focus sits, a focused non-default button included; Space presses the focused button; a disabled or busy default does nothing on Return.

**Approach:** Wrap the revset window's frame in `ZsDefaultButtonScope` whose default runs OK, except while a text field has the focus or the discard sheet asks (the window's existing text-field exception), and drop the Return branch of its `_onKey` (Esc stays). Wrap the clone form in `ZsDefaultButtonScope` whose default is Clone (its own guard already ignores an empty form or a running clone); the fields' `onSubmitted` become unreachable and go.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: change `ZsDefaultButtonScope` or other Story 14.27 code; touch other gold buttons (inspector, settings, error card, ref popover) — not named by item 1.

</intent-contract>

## Implementation Notes

Oneshot: two wrappers in two app files plus two widget tests, well under 100 lines.

- `app/lib/src/features/graph/revset_configs/revset_configs_window.dart` -- `_WindowFrame` wraps its `Focus(_root, _onKey)` in `ZsDefaultButtonScope`; the scope sits outside `_root` so Return with `_root` itself focused still runs OK. `_onKey` keeps Esc only; the library doc's "↩ outside a text field = OK" stays true.
- `app/lib/src/features/projects/projects_window.dart` -- `_CloneForm` content in `ZsDefaultButtonScope(onDefault: submit)`; `onSubmitted` removed from both clone fields.

Done as planned. `_default` on the revset controller runs OK unless a text field has the focus or the discard sheet asks; `_onKey` keeps Esc. The clone form's default is `ready && !busy ? submit : null`. Both class docs name the default button. Not touched: other gold buttons (inspector, settings remote form, config-file page, error card, ref popover) are inline panels or popovers, not named by item 1. Tests reach a focused button by Tab (`helpers/tab_walk.dart`) after focusing a field with `showKeyboard`; a tap on a ZsButton never focuses it.

Review patches: both clone fields keep their `onSubmitted` (a submit that reaches a field without a raw ↩ key event still clones; the scope takes the raw ↩ first, so nothing runs twice). New tests: ↩ on Cancel while the clone runs, ↩ in the URL field; the revset test asserts the draft is dirty first. The Projects class doc states the default in its own sentence.

## Verification

**Commands:**
- `cargo make test-app test/features/graph/revset_configs/revset_configs_window_test.dart` -- expected: pass
- `cargo make test-app test/features/projects/projects_window_test.dart` -- expected: pass
- `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `dart format --set-exit-if-changed` on the touched app files -- expected: no change

**Verification notes (checks run):**
- `cargo make test-app test/features/projects/projects_window_test.dart test/features/graph/revset_configs/ test/features/sync/push_sheet_test.dart` -- 278 passed (revset dir includes the real-worker test).
- `cargo make test-app test/widgetbook/ test/app/` (other tests that build these windows) -- 789 passed.
- `cargo make --allow-private test-dart-analyze` -- 0 findings.
- `dart format --set-exit-if-changed` on the 4 touched files -- 0 changed.

- After the review patches: `cargo make test-app test/features/projects/projects_window_test.dart test/features/graph/revset_configs/ test/features/sync/push_sheet_test.dart` -- 280 passed; `test-dart-analyze` -- 0 findings; `dart format --set-exit-if-changed` -- 0 changed.

**Witnesses** (each run red on the unchanged code, then green):
- `revset_configs_window_test.dart` "↩ with the focus on Cancel runs OK; ↩ in a text field does not" -- red: `expect(find.text('Discard changes'), findsNothing, reason: '↩ on Cancel is OK, not Cancel')` found the discard sheet (Cancel took ↩).
- `projects_window_test.dart` "Clone ↩ with the focus on Cancel clones; with the form not ready it does nothing" -- red: `expect(rig.id('projects-clone-url'), findsOneWidget, reason: 'Clone is off: ↩ does nothing, Cancel included')` found none (Cancel took ↩ and closed the form).
- `projects_window_test.dart` "Clone ↩ on Cancel while the clone runs does nothing" (written after the change; `projects_window.dart` stashed for one run) -- red: `expect(rig.repos.log, isNot(contains('cancel clone')), reason: 'Clone is busy: ↩ does nothing, Cancel included')` (Cancel took ↩ and stopped the clone).
- `projects_window_test.dart` "Clone ↩ in the URL field clones" is a guard, not a witness: ↩ in a field cloned before too, through the platform's submit, which a widget-test key event does not send (so it also failed in the stashed run, `Expected: true Actual: <false>` in the settle).

## Review Triage Log

### 2026-12-09 — Review pass
- verdicts: 19 findings — high 0, medium 5, low 10, false 2, maybe-false 2
- findings:
  - `[medium]` `[patch]` (verification-gap) ↩ from a clone field is not pinned by a test after `onSubmitted` was removed — added "Clone ↩ in the URL field clones"; `onSubmitted` restored as well.
  - `[false]` `[reject]` (verification-gap) every control in the new scopes now runs the default on ↩ — that is Ralph's decided rule (↩ runs the default wherever focus sits), not a defect.
  - `[low]` `[defer]` (intent-alignment a) other gold primaries without a scope (settings remotes form, inspector Save/Squash, config-file page, error card, ref popover) — pre-existing and not named by item 1; deferred.
  - `[low]` `[reject]` (intent-alignment b) ↩ in a revset text field no longer reaches the field's done action (unfocus) — the intent keeps the text-field exception (↩ there does not run OK); the fields have no submit, and passing ↩ through needs a new predicate on Story 14.27's scope.
  - `[low]` `[reject]` (intent-alignment c) the link, selects and Apply in the revset window are not exercised — the scope covers all controls by one mechanism, witnessed on Cancel; per-control tests add nothing.
  - `[medium]` `[patch]` (intent-alignment c) ↩ on Cancel while a clone runs now does nothing, untested — added "Clone ↩ on Cancel while the clone runs does nothing", seen red with the change stashed.
  - `[medium]` `[patch]` (intent-alignment d) ↩ from a clone field has no test — same patch as the verification-gap row.
  - `[false]` `[reject]` (intent-alignment f) `## Auto Run Result` missing — written at Finalize, with the commit hash.
  - `[low]` `[reject]` (blind-hunter 1) ↩ in a revset text field is dead — same as intent-alignment b; the intent says keep the exception, so dropping it is not open.
  - `[low]` `[patch]` (blind-hunter 2) the revset witness passes on a clean draft — added `expect(rig.state.draft.dirty, isTrue, …)` before the ↩.
  - `[medium]` `[patch]` (blind-hunter 3) busy ↩ on Cancel untested — same patch as intent-alignment c (busy).
  - `[medium]` `[patch]` (blind-hunter 4) ↩ from a clone field untested — same patch as the verification-gap row.
  - `[low]` `[reject]` (blind-hunter 5) other revset controls lost their own ↩, only Cancel checked — same as intent-alignment c; the decided rule.
  - `[low]` `[reject]` (blind-hunter 6) the `_asking` guard in `_default` is untested — while the discard sheet asks the focus sits in `ZsConfirmDialog`, outside the frame's scope; the guard is the old `_onKey` guard kept, and a test would need focus forced into the frame.
  - `[low]` `[patch]` (blind-hunter 7) the Projects class doc clause is ambiguous — the default now has its own sentence.
  - `[maybe-false]` `[defer]` (edge-case 1) the scope may take ↩ that commits an IME composition in a revset field — depends on whether the macOS embedder sends ↩ to the framework while composing; deferred, unverified.
  - `[maybe-false]` `[defer]` (edge-case 2) same for the clone fields (a clone could start with uncommitted composing text) — grouped with edge-case 1.
  - `[low]` `[reject]` (edge-case 3) ⌘↩ outside a text field no longer runs OK in the revset window — the old branch ran OK on ⌘↩ only by missing a modifier check; the scope leaves ⌘↩ to the sheet around by design.
  - `[low]` `[patch]` (edge-case 4) removing `onSubmitted` drops a submit that arrives without a raw ↩ key event — restored `onSubmitted` on both clone fields.

## Auto Run Result

Status: built

**Items:**
1. Fixed (bca8b0d7344600c5448a82c604d9cd790ecf90f4). Verified real: Cancel and Apply in the revset window and Choose…/Cancel in the clone form took ↩ themselves. The revset window's frame and the clone form now sit in a `ZsDefaultButtonScope`; ↩ runs OK (except from a text field or while the discard sheet asks) or Clone (nothing while Clone is off or busy).

**Files changed:**
- `app/lib/src/features/graph/revset_configs/revset_configs_window.dart` -- scope around the frame; `_default` replaces `_onKey`'s ↩ branch; doc names the default.
- `app/lib/src/features/projects/projects_window.dart` -- scope around the clone form; doc names the default.
- `app/test/features/graph/revset_configs/revset_configs_window_test.dart` -- witness for ↩ on Cancel, guard for ↩ in a field.
- `app/test/features/projects/projects_window_test.dart` -- witnesses for ↩ on Cancel (form off, form ready, clone busy); guard for ↩ in the URL field.

**Review:** 19 findings. Patched 4 entries (2 medium: ↩ from a clone field untested, busy ↩ untested; 2 low: dirty-draft assertion, doc sentence; `onSubmitted` restored). Deferred 2 (other inline gold primaries, low; IME composition under the scope, medium unverified). Rejected 9 with reasons in the triage log (decided rule, intent keeps the text-field exception, `_asking` guard unreachable by focus, ⌘↩ incidental, Auto Run Result written here).

**Follow-up review recommended:** false. Patched: high 0, medium 2, low 2. Every patch is a test or a one-line restore that ran green; no unverified risk remains in the patched code (the IME question is deferred, not patched).

**Verification:** see Verification notes: app tests for the two windows, the push sheet, widgetbook and app (280 + 789 passed), `test-dart-analyze` 0 findings, `dart format` clean. Full gate not run (gate rule).

**Residual risks:** IME composition with ↩ inside a default-button scope is unverified on macOS (deferred). Other inline gold forms stay without a scope (deferred).
