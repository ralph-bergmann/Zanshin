---
title: 'Zs controls and the window chrome — keyboard, focus and hover'
type: bugfix
ticket: '6'
created: '2026-12-06'
status: done
baseline_revision: '5acd985f4ba7894b740f078bf4a1cb64f2170073'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment, witness-audit]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-zs-controls-and-the-window-chrome-keyboard-focus-and-hover-f.md
warnings: [oversized]
deferred:
  - summary: 'Criterion 9, Marionette run in the catalogue (Ralph): Controls › Select › Long list — open it, press ↓ (and End, then typeahead "remote-5") past the window edge and see the highlighted row scroll fully into view; Controls › Button › Large primary over glass — screenshot showing the disabled large primary still blurring the busy backdrop and faded whole, ring included.'
    evidence: 'The use cases exist (app/widgetbook/folders/controls.dart: _selectLong, _buttonOverGlass, over app/widgetbook/over_busy_canvas.dart); this unattended run allows no flutter run, Marionette or backgrounded process. Widget-level witnesses are green: zs_select_test "a key move scrolls the highlighted row fully into view…", zs_button_test "the disabled large primary keeps its glass blur…".'
    resolved: >-
      2026-12-07 — checked in the running catalogue (Claude): End and typing scroll the highlighted row fully into
      view, and the disabled large primary keeps its blur and is faded whole. The typeahead got "remote", not
      "remote-5". Seen with it: a pointer resting on the list takes the highlight when a key scrolls it; reported to
      Ralph.
  - summary: 'Criterion 6, VoiceOver listen (Ralph): the Settings window tabs read as tabs with their selected state in a tab bar, not as buttons; a disabled tab still reads as a tab.'
    evidence: 'Semantics witness green: zs_segmented_test "VoiceOver: tabs are tabs with a selected state in a tab bar, not buttons; a disabled tab is a tab" (role tab/tabBar, Flutter role checks pass). A real VoiceOver listen needs the running app, which this run does not start.'
  - summary: >-
      A full-screen entry that takes longer than the 2 s failure check is restored (toolbar shown, overlay
      unsuppressed), and the late didEnterFullScreen only cancels the check, so the toolbar would stay over the
      full-screen content until exit.
    evidence: |-
      Review of 2026-12-06 (blind hunter, edge-case hunter). Unverified: it holds only if AppKit adds `.fullScreen` to
      `styleMask` after 2 s in a slow transition. Settle it by logging `styleMask` over a real entry under load; the
      fix would hide toolbar and overlay again in `handleWindowDidEnterFullScreen`. `WindowChromeHost` uses the same
      2 s heuristic.
    location: >-
      app/macos/Runner/MainWindowChrome.swift (handleWindowDidEnterFullScreen)
    severity: medium (unverified)
    resolved: >-
      2026-12-06 — fixed (plan-14-6-closing-run, commit 1333cd47): a late didEnterFullScreen hides the toolbar and suppresses the overlay again; XCTest.
  - summary: >-
      If the failure check fires while `styleMask` already holds `.fullScreen` mid-transition and the entry then
      fails, the failure goes undetected and the toolbar and overlay stay hidden.
    evidence: |-
      Review of 2026-12-06 (edge-case hunter). Unverified: depends on when AppKit sets and clears `.fullScreen` around
      a failed entry; only the engine's window delegate hears `windowDidFailToEnterFullScreen(_:)`. Settle it with a
      forced failed entry (e.g. a second display change during the animation) and a log of `styleMask`.
    location: >-
      app/macos/Runner/MainWindowChrome.swift (handleWindowWillEnterFullScreen, the failure check)
    severity: medium (unverified)
    resolved: >-
      2026-12-08 — decided (Ralph): no change and no ticket; never seen, to be taken up only if it happens.
  - summary: >-
      Question for Ralph: should `ZsTextField` (and the search field's text entry) also keep a keyboard focus it has
      when disabled? Today it drops it: its reason wrapper is `IgnorePointer(ExcludeFocus(…))` and its `TextField`
      gets `enabled: !disabled`.
    evidence: |-
      Pre-existing; not changed by this story. Scope item 10 says "for every control", criterion 14 names button,
      split-button part, checkbox, radio, segment and select. Keeping a text field focused while disabled needs a
      read-only, caret-less state, a product decision. Proposal: no, a disabled text field drops the focus as now.
    location: >-
      packages/zanshin_ui/lib/src/controls/zs_text_field.dart:641-647, :739
    severity: low
    resolved: >-
      2026-12-06 — decided (Ralph): no, a disabled text field drops the focus as now.
  - summary: >-
      If the macOS embedder does not map `SemanticsRole.tab` / `tabBar` to an accessibility tab role, VoiceOver reads
      the Settings tabs with no role at all, worse than the old "button".
    evidence: |-
      Follow-up review of 2026-12-06 (blind hunter). Unverified: the widget test reads only Flutter's semantics tree.
      The VoiceOver listen already deferred above settles it (or Accessibility Inspector on the Settings window).
    location: >-
      packages/zanshin_ui/lib/src/controls/zs_segmented.dart (track and segment roles)
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Traces:** R6

**Problem:** Ten findings in `packages/zanshin_ui` and the runner (report §2.6, §9.2) plus one decision from 14.19 (D9): a keyboard move does not scroll the menu/select highlight into view (U1); an open menu stays open when its window stops being key (U2); typeahead eats ⌘/⌃/⌥ letters (U3); hover does not come back when a control is enabled under the pointer, and a disabled reason rebuilds the control (U4); tabs read as buttons (U5); a failed full-screen entry leaves the project window without toolbar (U6); the disabled large primary loses its glass blur (N6); the resize line fades after a release on the edge (N7); a chosen radio takes row hover and a radio's own hover dies in touch highlight mode (N8); a split-button part does not brighten on keyboard focus (N9); a disabled control drops the keyboard focus it has (criterion 14).

**Approach:** The story file (in `context:`) is the spec: its 14 criteria bind. Reproduce each finding in a widget test (U6: XCTest) that taps, hovers or types into the control and reads the control, see it red, then fix it where the defect is. A finding that does not reproduce gets no fix and is named in `## Auto Run Result` with the reason.

## Boundaries & Constraints

**Always:**
- R6. Reproduce first; a non-reproducing finding gets no fix. A defect or result for later goes into frontmatter `deferred:` as a map with `summary` and `evidence`.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- Controllers hold no widget, `State` or `BuildContext` (project-context.md, "Flutter widgets and their controllers"); a scroll that needs a row's context happens in the panel's `State` or a view widget.
- New `///` docs on new public items; comments say why and name no story, epic or finding id; rewritten comments drop such ids.
- U3: first check how Flutter reports `event.character` with ⌘ held (widget test and the macOS engine source); if ⌘ yields no character, the ⌘ case does not reproduce: say so in `## Auto Run Result`. ⌃ and ⌥ are fixed either way if they reproduce.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Do not change which keys activate a control (14.27), the menu's own keys (↑ ↓ Home End ↩ Space → ← Esc Tab) or the typeahead's timing, or what `WindowChromeHost` reports to Dart.
- Not here: one menu session for `ZsMenuAnchor`/`ZsSelect`, one drag core for `ZsResizeEdge`/`ZsSplitDivider`, the token tables (all 14.15). No design-system change (the DS already says what the criteria ask).
- No `flutter run`, Marionette or backgrounded process in this unattended run: criterion 9's Marionette run and screenshot, and criterion 6's VoiceOver listen, go to `deferred:` for Ralph; the catalogue use cases themselves are built here.
- No publish to claude.ai; no Rust, schema or FFI change.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R6-U1 | Key move past the edge | menu/select with 40 rows in an 800×600 view; ↓ to a row below, End, Home, ↑ wrap, typeahead to a far row | list scrolls until the row is fully visible; ↩ activates that row; a move to an already visible row leaves the offset | — |
| R6-U2 | Window stops being key | open menu + open submenu, or open select; re-pump with `ZsAppearance(inactive: true)` | menu, submenu and list close; no `onSelected`, select value unchanged; focus on the trigger | — |
| R6-U3 | Modified letter | menu open, highlight on row 1, a "Write…" row lower; ⌘W, ⌃W, ⌥W | highlight stays; key result ignored (reaches the app); W and ⇧W still jump | — |
| R6-U4 | Enable under the pointer | pointer resting on an enabled control; disable, enable (with and without reason), no pointer move | no hover while disabled; hover look back once enabled | — |
| R6-U4b | Reason toggled | control with a stateful child; add, then remove `disabledReason` | the child's `State` survives; tooltip shows the reason; no pointer, key or Tab stop while disabled | — |
| R6-U5 | Tabs semantics | `ZsSegmented` tabs variant, one segment disabled with a reason | segments role `tab` with selected state, not button; track role `tabBar`; disabled tab still `tab`; standard/inset unchanged (radios in a group) | Flutter's role asserts must not fire |
| R6-U6 | Failed full-screen entry | `willEnterFullScreen` posted, window never enters full screen | after the failure check the toolbar is visible and the overlay unsuppressed; with `didEnterFullScreen` posted both stay hidden past the check | — |
| R6-N6 | Disabled large primary | `ZsButton(size: lg, variant: primary)` without `onPressed`, default appearance | a `BackdropFilter` is present with no `Opacity`/`FadeTransition` above it; the face, ring, icon and label show at `disabledOpacity` | — |
| R6-N7 | Release on the strip | drag a `ZsResizeEdge`, release over its strip | the line stays at full alpha, no fade, no `--delay-resize` wait; released off the strip it fades on `--dur-hover` | — |
| R6-N8 | Radio hover | group with one chosen; pointer on chosen row off the circle; on an unchosen row; on the chosen circle; after a click (touch mode) and after a key (traditional) | chosen row: no veil; unchosen row: edge `textMuted`; chosen circle: veil; bare radio hover works in both modes | — |
| R6-N9 | Split part focus | quiet `ZsSplitButton`, Tab to label part, then chevron | focused part text/glyph `--text`, other part `--text-muted`, no hover fill; primary unchanged | — |
| R6-14 | Disabled keeps focus | button, split-button part, checkbox, radio, segment, select focused with ring; disable (with/without reason) | keeps focus and ring; Tab moves on from it; no key/pointer/activation; an unfocused disabled control is skipped by Tab and a click moves no focus; enabled again it acts on ↩/Space at once | — |

</intent-contract>

## Code Map

All `lib/` and `test/` paths below are under `packages/zanshin_ui/` unless they start with `app/`.

- `lib/src/controls/zs_control_core.dart` -- the state core of 17 controls. `_CoreController.follow` (:280-320) clears hover on disable but never re-syncs it on enable (U4); `_syncHover` (:353) already folds hovering, inactive and interactive. `_CoreBody.build` (:457-463) adds `ZsTooltip > IgnorePointer > ExcludeFocus` only with a reason: a second tree shape (U4) that also drops focus (14). `_CoreInput` (:521-528) `FocusableActionDetector(enabled: !disabled)` turns `canRequestFocus` off, which unfocuses a focused node (14). `_CoreSemantics` (:574-599) does not forward `s.role` (U5). `_CoreVisual` (:488-490) puts `Opacity` over the whole control (N6). `dimWhenDisabled` exists but nothing passes `false`.
- `lib/src/controls/zs_focus_ring.dart` -- `ZsFocusRing` paints the ring with `ZsColors.focusRing` (:110, :143-154); `zsRingFollowsInput` sets `alwaysTouch` on every pointer down (:181-185) and `alwaysTraditional` on a navigation key.
- `lib/src/controls/zs_menu_panel.dart` -- shared by menu, select list and the text field's context menu. `ZsMenuPanelController` (:169-) keeps `_hi` (:224) and `_keyboard` (:230); `_moveKey` (:545-564), `_type` (:503-519), `_typeKey` (:611-618, no modifier check), `_handleKey` (:522-542). `_PanelBody` is `SingleChildScrollView(controller: widget.scrollController) > Column` (:702-713); optional `rowKeys` (:117-118, only the select passes them). Highlight test at :742.
- `lib/src/controls/zs_select.dart` -- `_SelectList` builds a `ZsMenuPanel` (:675-690) with rowKeys and a per-opening `ScrollController` (`_scrollFor`, :267-274); Esc → `_dismiss` = `_close(refocus: true)` (:286-294); click outside `_close(refocus: false)` (:671-672).
- `lib/src/controls/zs_menu_anchor.dart` -- `ZsMenuController._dismiss` (Esc, refocus) (:329), `_close({refocus})` (:321-327); panel wired with `onDismiss: controller._dismiss` (:448), no rowKeys/scrollController (:436-449). Submenus are nested `RawMenuAnchor`s (zs_menu_panel.dart:381, :757).
- `lib/src/design/zs_appearance.dart` -- `ZsAppearance.of(context).inactive` (:26, :34); the app drives it per window (`app/lib/src/features/window/zanshin_window_root.dart:100`). The overlay panel inherits it from the anchor.
- `lib/src/controls/zs_segmented.dart` -- track `Semantics(container, label, explicitChildNodes)` (:176-180); segments are `ZsControlCore` with `button: true, selected:` for tabs (:341-347); `ExcludeFocus(excluding: i != stop)` (:197-199) with `_tabStopOf` (:290-299) skipping disabled segments — drops a focused segment that gets disabled (14).
- `lib/src/controls/zs_button.dart` -- `ZsControlCore` (:128-140); `_ButtonPainted` wraps the large primary in `ZsSurface(filter: elevation.glassBlur, …)` (:341-358).
- `lib/src/materials/zs_fade.dart`, `lib/src/materials/zs_surface.dart` (:118-159) -- `ZsFade` is an inherited opacity that `ZsSurface` applies inside its `BackdropFilter` (content, filter alpha, shadows). Reuse it; do not add an `Opacity`.
- `lib/src/controls/zs_split_button.dart` -- each part a `ZsControlCore` (`_SplitPart`, :232-244); `_SplitPartFace` (:268-284) `lit = hovered || pressed` ignores `focusVisible`; fill `_splitPartFill` (:248-256); chevron glyph = part text at .8 (:326-330).
- `lib/src/controls/zs_radio.dart` -- on `RawRadio` (:128-); hover `= enabled && !inactive && (states.hovered || rowHovered)` (:141): row hover reaches a chosen radio, and `states.hovered` comes from `RawRadio`'s hover highlight, off in touch mode. `RawRadio(enabled: widget.enabled)` drops focus on disable (14).
- `lib/src/controls/zs_radio_group.dart` -- `_RadioRow` (:105-152): `ZsHoverPressBuilder` passes `rowHovered`; reason wrapper `ZsTooltip > IgnorePointer > ExcludeFocus` (:145-149).
- `app/lib/src/features/bookmarks/ref_delete_sheet.dart:157-205` -- the other `ZsRadio` user with a row; keep it working.
- `lib/src/controls/zs_resize_edge.dart` -- `_EdgeDrag.hover` (:375-391) restarts the `--delay-resize` timer on every enter; `dragStart`/`dragEnd` (:331-372) show/hide a window-wide cursor portal (:457-462) that likely makes the strip's regions see exit during the drag and enter after it (inferred, not run); `shown` (:544-545); fade via `ZsLerpBuilder` (:560-571).
- `app/macos/Runner/MainWindowChrome.swift` -- observes will/didExit full screen (:156-180); `handleWindowWillEnterFullScreen` (:342-345) suppresses the overlay and hides the toolbar; `handleWindowDidExitFullScreen` (:349-354) restores. No failure handling, no `didEnterFullScreen`.
- `packages/zanshin_shell_macos/macos/zanshin_shell_macos/Sources/zanshin_shell_macos/WindowChromeHost.swift:17-20, :107-109, :183-218` -- prior art (read-only): 2 s `DispatchWorkItem` after `willEnter`, cancelled on didEnter/didExit, failure = still not `.fullScreen`.
- `app/macos/RunnerTests/RunnerTests.swift` -- `plainWindow()` (:110-117), `settle()` (:120-124), `testFullScreenHidesTheToolbar` (:233-248) posts the notifications directly.
- `app/widgetbook/folders/controls.dart` -- `_buttonMatrix` (:333-361, no large primary), `_selectMatrix`/`_selectInteractive` (:1035-1078). `app/widgetbook/folders/materials.dart:150-192` -- private `_OverCanvas` (a `BackdropGroup` over `_BusyCanvas`) and `_BusyCanvas`/`_Stripes`: the busy backdrop to share.
- Tests and helpers: `test/helpers/zs_host.dart` (`zsHost(..., appearance:)`, :18-20, re-pump keeps the overlay, :65-69); `test/helpers/controls.dart` (`useMacFocus`, `hover`, :11-27); `test/controls/zs_menu_anchor_test.dart` (`_openByKey` :988-994, `_highlighted` :983-986, moves :112-137, typeahead :139-153, Esc focus :185-199, `_host(appearance:)` :941-951); `test/controls/zs_select_test.dart` (`_select(appearance:)` :235-270, 40 rows :82-94, ↓ opens :164-192); `test/controls/zs_control_core_test.dart` (inactive flip :188-199, touch-mode hover :202-212); `test/controls/zs_segmented_test.dart:131-148`; `test/controls/zs_button_test.dart:129-135, :319-338`; `test/controls/zs_resize_edge_test.dart:248-296` (no assertion after release, :278-279); `test/controls/zs_radio_test.dart:63-73`; `test/controls/zs_split_button_test.dart` (`_part` :155-156; host is primary only). Ancestor assertion pattern: `app/test/.../shell_toasts_test.dart:447-455`.

## Tasks & Acceptance

**Execution:**
- [x] `test/controls/*_test.dart` -- write each witness first and run it red: U1/U2/U3 in `zs_menu_anchor_test.dart` and `zs_select_test.dart`; U4, U4b and 14 in `zs_control_core_test.dart` (plus a focused-then-disabled case each in the button, split-button, checkbox, radio, segmented and select tests); U5 in `zs_segmented_test.dart`; N6 in `zs_button_test.dart`; N7 in `zs_resize_edge_test.dart`; N8 in `zs_radio_test.dart`; N9 in `zs_split_button_test.dart` -- witnesses at the level of the defect.
- [x] `lib/src/controls/zs_control_core.dart` -- (U4) re-sync hover on every disabled change, not only on disable; (U4b) one tree shape with and without a reason, so the control's subtree keeps its elements; (14) a focused control stays focusable while disabled and keeps its ring, an unfocused disabled one is not focusable; while disabled no shortcut, action or activation runs; (U5) forward `s.role`; (N6) an opt-in that dims a disabled control through `ZsFade` and a dimmed ring instead of `Opacity` -- fixes land in the shared core.
- [x] `lib/src/controls/zs_focus_ring.dart` -- let the core dim the ring for the `ZsFade` path (e.g. an opacity input) without changing rings elsewhere -- N6's "whole button" includes the ring.
- [x] `lib/src/controls/zs_button.dart` -- large primary takes the core's fade path; its `ZsSurface` sits under `ZsFade(opacity: disabledOpacity)` when disabled -- N6.
- [x] `lib/src/controls/zs_segmented.dart` -- tabs: segments `role: SemanticsRole.tab` with `selected`, no `button`; track `role: SemanticsRole.tabBar`; standard/inset unchanged; a focused segment that becomes disabled stays out of `ExcludeFocus` -- U5, 14.
- [x] `lib/src/controls/zs_menu_panel.dart` -- (U1) after a keyboard or typeahead move, the panel `State` scrolls the highlighted row fully into view through its own `ScrollPosition.ensureVisible` (both `keepVisibleAtEnd` and `keepVisibleAtStart`), using row keys it owns when none are given; (U2) a top-level panel calls `onDismiss` when `ZsAppearance.inactive` turns true; (U3) `_typeKey` ignores a key with ⌘, ⌃ or ⌥ held (⇧ allowed) -- one fix covers menu, select and context menu.
- [x] `lib/src/controls/zs_select.dart`, `lib/src/controls/zs_menu_anchor.dart` -- only what U1/U2 need beyond the panel (e.g. submenus closing with their root, focus back on the trigger) -- keep Esc, click-outside and pick paths as they are.
- [x] `lib/src/controls/zs_resize_edge.dart` -- a release over the strip leaves the line shown without a fade and without the delay; a release off the strip fades as now -- N7.
- [x] `lib/src/controls/zs_radio.dart` -- own `MouseRegion` hover (independent of the highlight mode, forced states still win); row hover lifts only an unchosen radio; a focused radio that becomes disabled keeps focus and ring and takes no key, pointer or activation -- N8, 14.
- [x] `lib/src/controls/zs_radio_group.dart` -- the reason wrapper keeps a focus the radio already has -- 14.
- [x] `lib/src/controls/zs_split_button.dart` -- a quiet part with visible focus shows `--text` for text and glyph, no hover fill; primary unchanged -- N9.
- [x] `app/macos/Runner/MainWindowChrome.swift` -- on `willEnterFullScreen` schedule a failure check (2 s, injectable for tests); cancel it on `didEnterFullScreen`/`didExitFullScreen`; when it fires and the window is not `.fullScreen`, restore as `handleWindowDidExitFullScreen` does -- U6, same detection as `WindowChromeHost`.
- [x] `app/macos/RunnerTests/RunnerTests.swift` -- failed entry restores toolbar and overlay; a successful entry (`didEnterFullScreen` posted) keeps both hidden past the check -- U6 witnesses.
- [x] `app/widgetbook/folders/controls.dart` (+ a shared public busy-backdrop widget moved out of `materials.dart`) -- a select use case with more rows than fit the window; the disabled large primary beside the enabled one over the busy backdrop -- criterion 9.

**Acceptance Criteria:**
- R6-AC1: WHILE the story's 14 criteria hold, each finding that reproduced has a witness seen red before its fix, listed under Witnesses.
- R6-AC2: WHEN a finding does not reproduce, the plan's `## Auto Run Result` shall name it with the reason, and it gets no fix.
- R6-AC3: WHEN the run ends, `deferred:` shall hold Ralph's catalogue Marionette run (select ↓ past the window edge; screenshot of the disabled large primary's blurred backdrop) and the VoiceOver listen to the Settings window's tabs.
- R6-AC4: WHEN `ZsSegmented`'s tabs variant is built with semantics on, Flutter's role checks shall not assert.

## Implementation Notes

- **Core (`zs_control_core.dart`).** `follow` re-syncs hover on every change of the disabled flag (U4). The control's subtree sits under a `KeyedSubtree` with a `GlobalKey` that the controller owns, so a reason's `ZsTooltip > IgnorePointer` coming and going reparents the subtree instead of building it anew (U4b); `_CoreSemantics` is now the outermost widget, so the tooltip's overlay node never sits between a tab bar and its tab. `FocusableActionDetector(enabled: !disabled || focus.hasFocus)` keeps a focused control focusable; while disabled its shortcut map stays and every action is an `_Inert` one (disabled), because dropping the maps changes the detector's tree and drops the focus. `_handleFocusChange` rebuilds when a disabled control loses focus, so Tab skips it after (14). `_CoreSemantics` forwards `s.role` (U5). New `dimThroughFade`: the disabled control dims through `ZsFade` and a dimmed ring instead of `Opacity` (N6). The `ZsFade`/`Opacity` wrapper stays in the tree at opacity 1 while enabled, so toggling the disabled flag keeps the painted child's state.
- **`zs_focus_ring.dart`.** New `opacity` input (default 1) multiplies the ring colour's alpha; only the core's fade path sets it.
- **`zs_button.dart`.** The large primary passes `dimThroughFade: true`.
- **`zs_segmented.dart`.** Tabs: track `role: tabBar`, segments `role: tab` with `selected` (no `button`). `_SegmentedController.excludes` keeps a disabled segment that has the focus out of `ExcludeFocus` (14).
- **`zs_menu_panel.dart`.** The controller sets `_reveal` on ↑ ↓ Home End and on a typeahead hit; the panel `State` listens and, after the frame, calls `ScrollPosition.ensureVisible` with `keepVisibleAtEnd` then `keepVisibleAtStart` on its own position (U1). The `State` owns a `ScrollController` and row keys when the owner gives none and passes both to `_PanelBody`. `didChangeDependencies` watches `ZsAppearance.inactive`: a false → true change on a top-level, non-closing panel calls `onDismiss` in a microtask (U2); a submenu goes with its parent. `_typeKey` returns ignored while ⌘, ⌃ or ⌥ is held (U3). `zs_select.dart` and `zs_menu_anchor.dart` needed no change: their `onDismiss` is Esc's path, which closes the submenus and refocuses the trigger.
- **`zs_resize_edge.dart`.** `dragEnd` takes `over` (the release's local position inside the strip): released over the strip the hover counts as aged at once, and `shown` also holds on `inside && aged && !inactive`, so the line does not drop in the frame before the mouse tracker's enter (N7).
- **`zs_radio.dart`.** The radio's own `MouseRegion` drives its hover (independent of the highlight mode; forced states still win); row hover lifts only an unchosen radio (N8). While disabled and focused (`held`), `RawRadio` stays enabled so it keeps the focus; an `IgnorePointer` and a `Focus.onKeyEvent` that eats ↩/Space stop pointer and activation, and a `Semantics` override reads it disabled, checked state and group kept. Every wrapper stays in the tree whatever `held` is. The radio face moved into `_RadioFace` (the analyzer's length limits).
- **`zs_radio_group.dart`.** `_RadioRow` is a `StatefulWidget` that owns a `GlobalKey` on the row; the row is always under an `Opacity`; the reason wrapper is `ZsTooltip > IgnorePointer` without `ExcludeFocus` (14).
- **`zs_split_button.dart`.** A part is lit on `focusVisible` too; the fill function is unchanged, so focus adds no fill (N9).
- **`MainWindowChrome.swift`.** `willEnterFullScreen` schedules a `DispatchWorkItem` after `fullScreenEntryTimeout` (2 s, settable by tests); `didEnterFullScreen` (newly observed) and `didExitFullScreen` cancel it; when it fires and the window is not `.fullScreen`, `restoreAfterFullScreen()` (the old exit body) runs (U6).
- **Catalogue.** `app/widgetbook/over_busy_canvas.dart` holds the public `OverBusyCanvas` (moved from `materials.dart`'s private `_OverCanvas`/`_BusyCanvas`/`_Stripes`). Controls › Button gains "Large primary over glass", Controls › Select gains "Long list" (60 rows) through an optional `more:` on `_family`.
- **App tests adapted to the new behaviour.** `push_sheet_test.dart`: Push, disabled while the check runs, now keeps the focus (criterion 14) instead of losing it. `projects_window_test.dart`: the in-hand row opacity is read from the first `Opacity` under the row's `Draggable` (`rowOpacity`), because the controls in the row now hold an `Opacity` of their own at 1.
- **Review fixes (2026-12-06):**
  - `_Inert` (core) now takes the key and does nothing (enabled, `invoke` returns null, consumes the key). Before, it declined, so a disabled control's own key (↓ on a select, slider or divider) fell through to the app's shortcuts and moved the focus away.
  - Core and radio keep a disabled control focusable while the focus manager parks the focus on `rootScope` (app inactive, macOS `suspendAndRestore`), so the focus comes back on resume. The kept focus ends, and the control rebuilds as no Tab stop, once the parked focus moves to another node: the core and `_RadioController` listen to `FocusManager.instance` while the focus is parked (`_keptFocus`, `_focusMoved` / `_focusChanged`).
  - `zs_button.dart`: one `_glass` getter (large primary) for both the fade opt-in and the glass surface.
  - `_CoreVisual` comment corrected: at 1 the `Opacity` is still a repaint boundary with an opacity layer at full alpha.
  - `MainWindowChrome.swift`: `handleWindowDidExitFullScreen` has its doc comment again.
  - Catalogue: "Large primary over glass" now shows two primary "New change" buttons, one enabled and one disabled with a reason.
  - Tests: new shared helper `suspendFocusWhileInactive()` in `test/helpers/controls.dart`. `zs_slider_test` gains a disabled-reason key test. `zs_select_test` checks the focus after ↓. `push_sheet_test` has a reworded reason and checks that ↩ during the check pushes nothing.
- **Follow-up review fixes (2026-12-06):**
  - `zs_segmented.dart`: `_SegmentedController.excludes` now excludes only enabled segments other than the Tab stop; a disabled segment is left to its core, which keeps a focus it has (also while the focus is parked on the root scope) and is otherwise no Tab stop. Before, a rebuild while the app was inactive put the kept segment under `ExcludeFocus`, so the focus manager could not give the focus back on resume.
  - `zs_menu_panel.dart`: the top-level function `_reveal` is now `_revealRow`, apart from the controller's `_reveal` flag.
  - Tests: enabled controls and radio rows pinned at full opacity; a bare held radio in a live group takes no click; the held radio's checked state; the radio's parked-focus listener (focus moved elsewhere while inactive); the disabled tab's parent is the tab bar; a menu opened in an inactive window stays open; `_fullLine` compares all four channels; `_noop` moved above `_other`'s doc comment.

## Plan Change Log

- U4b: one tree shape through a `GlobalKey` reparent instead of an always-present inert `ZsTooltip`. `RawTooltip` cannot be made inert without blocking the tooltips of the widgets around it, and the reparent keeps elements, `State` and focus.
- `_CoreSemantics` moved outermost (above the reason's tooltip): the tooltip's `OverlayPortal` adds a semantics node, and Flutter's role check asserts when a tab bar's child is not a tab.
- Disabled focus: the design note's "passes no shortcuts/actions while disabled" became "keeps the maps, every action an inert one": `FocusableActionDetector` builds no `Actions`/`Shortcuts` for empty maps, and that change of tree drops the focus.
- Radio: a `Semantics` override (enabled false, checked, in a mutually exclusive group) while held, because the ignoring `IgnorePointer` drops `RawRadio`'s semantics, its checked state included.
- The code map's "`dimWhenDisabled` exists but nothing passes `false`" is wrong: `app/lib/src/features/graph/graph_inspector.dart:3167` passes `false`. Unchanged; the new `dimThroughFade` is a separate opt-in.
- Segmented: the focused-and-disabled exception moved into `_SegmentedController.excludes`, to keep `build` within the analyzer's length limit.
- Two app tests changed with the behaviour (see Implementation Notes); not in the plan's file list.
- Seen, not changed: `lib/src/controls/zs_text_field.dart:645` has its own `ExcludeFocus` reason wrapper; the text field is not among criterion 14's controls.

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 35 findings — high 0, medium 6, low 17, false 5, maybe-false 7
- findings:
  - (blind-hunter)
  - `[low]` `[reject]` ⌥ check drops typeahead of ⌥-composed characters (German `@`, `[`) — criterion 3 asks for exactly this (⌥W ignored); menus whose rows start with an ⌥-composed character are rare, and telling a composed character from a shortcut adds branches.
  - `[medium]` `[patch]` `_Inert` declines the key, so ↓ on a focused disabled select/slider/divider falls through to the app's arrow shortcuts and moves the focus — fixed: the inert action takes the key and does nothing; witness "a focused control's own key, disabled, reaches neither the app's shortcut nor moves the focus" red `(1, 0) vs (1, 1)`; select test asserts the focus after ↓.
  - `[low]` `[reject]` arrows on a held radio or segment still choose another option — for a disabled group nothing is chosen (the group's callback is null and the others are disabled); for one disabled option the arrows act as from an enabled one, which criterion 14 allows ("Tab moves on from it as from an enabled control").
  - `[low]` `[patch]` push sheet test: stale `reason:` and no ↩ during the check — fixed: reason reworded; ↩ during the check asserts nothing is pushed.
  - `[maybe-false]` `[defer]` a late `didEnterFullScreen` after the check fired does not hide toolbar and overlay again — same root cause as the edge-case hunter's first row; deferred there (medium unverified).
  - `[low]` `[patch]` `handleWindowDidExitFullScreen` lost its doc comment; no tests for the didExit cancel or a second willEnter — doc comment restored; the extra tests rejected: a missed cancel only restores twice (idempotent), a re-entry reschedules through the same code.
  - `[maybe-false]` `[reject]` the Opacity now always in the tree may let app tests read a control's Opacity at 1 — the full app suite is green and the one test that read the nearest Opacity was adapted; settling it means reading each cited test's finder; if true it is low.
  - `[low]` `[patch]` glass condition written twice in `zs_button.dart` — fixed: one `_glass` getter.
  - `[maybe-false]` `[reject]` focus brightening missing on `ZsIconButton`/`ZsButton` — pre-existing; the DS rule cited (actions.css:68) is the split button's; settling it needs the DS's rule for the other buttons; if true it is low and not this story's finding.
  - `[low]` `[reject]` `ZsFocusRing.opacity` has no range assert — only the core passes it, from `disabledOpacity`.
  - `[low]` `[reject]` `ZsRadio` rebuilds on every focus change — negligible cost; a radio is a 15 px painter.
  - `[low]` `[reject]` Home on a tall menu with a head leaves the head scrolled out — criterion 1 asks for the row fully visible, which holds; a jump to offset 0 adds a branch.
  - `[low]` `[reject]` no test for the enabled large primary under `ZsFade(1)` nor the disabled one without focus — the existing large-primary tests run the enabled path; the N6 witness covers the disabled path.
  - (edge-case-hunter)
  - `[maybe-false]` `[defer]` a full-screen entry slower than the 2 s check is restored, then `didEnterFullScreen` does not hide again — same heuristic as `WindowChromeHost`; settling it needs AppKit's `styleMask` timing during the transition (deferred, medium unverified).
  - `[maybe-false]` `[defer]` the check fires mid-transition with `.fullScreen` already set, then the entry fails late and goes undetected — same as above (deferred, medium unverified).
  - `[medium]` `[patch]` on macOS `FocusManager` parks the focus on `rootScope` while the app is inactive; a disabled control that held the focus rebuilt unfocusable and lost it on resume — fixed in the core: it stays focusable while the focus is parked; witness "…gets its focus back when the app is active again" red `Expected: true Actual: <false>`.
  - `[medium]` `[patch]` same for the held radio — fixed in `zs_radio.dart`; witness in `zs_radio_test.dart` red `Expected: true Actual: <false>`.
  - `[low]` `[reject]` arrow on a held radio selects a sibling or wraps to itself — same as the blind hunter's arrow finding.
  - `[low]` `[patch]` the Opacity at 1 is a repaint boundary with an opacity layer (`RenderOpacity.alwaysNeedsCompositing`), contrary to the comment — comment corrected; the structural change (Opacity only while dimmed, plus a second GlobalKey) rejected until measured (epic C4).
  - `[low]` `[reject]` ⌥-composed letters cannot be typed ahead — same as the first finding.
  - `[medium]` `[patch]` `_Inert` lets arrows reach the app's `DirectionalFocusIntent` — same root cause and fix as the blind hunter's `_Inert` finding.
  - (verification-gap)
  - `[medium]` `[patch]` no test shows a focused slider given a reason takes no key — added "a focused slider given a disabled reason keeps its focus and takes no key", red `Actual: [51.0, 100.0]` with the inert actions taken out.
  - `[low]` `[patch]` no test shows a held radio stops being a Tab stop after the focus leaves — added "a focused radio disabled is no Tab stop once the focus left it", red at "Shift-Tab skips the disabled radio" with the focus listener taken out.
  - (intent-alignment)
  - `[medium]` `[patch]` the catalogue's "Large primary over glass" built quiet buttons (no `variant`), so nothing blurs — fixed: both `variant: primary`, label "New change", the second disabled.
  - `[false]` `[reject]` N6 fades through `ZsFade` per part instead of a group opacity — the ticket asks for exactly this ("It fades through `ZsFade`").
  - `[low]` `[reject]` U2 is driven by `ZsAppearance.inactive`, not Flutter's view focus; a panel opened while inactive does not close — the app drives `inactive` per window (zanshin_window_root.dart:100); a menu cannot be opened by the user in an inactive window.
  - `[low]` `[reject]` U3's stand-in for the app's menu commands is a `CallbackShortcuts`; ⌘, not exercised — ⌘, runs the same modifier check as ⌘W.
  - `[false]` `[reject]` U4b keeps two tree shapes with a `GlobalKey` instead of one — criterion 5's observable (no child rebuilt, state kept) holds and is witnessed; the Plan Change Log gives the reason.
  - `[maybe-false]` `[defer]` `ZsTextField` still drops its focus when disabled (`ExcludeFocus` in its reason wrapper, `TextField(enabled: false)`) — pre-existing; item 10 says "every control", criterion 14 names six controls without the text field; deferred for Ralph's reading.
  - `[low]` `[reject]` per-control focus tests check less than the core test (ring, Tab) — the core test covers the whole criterion for every core-based control; the radio's Tab gap was patched above.
  - `[low]` `[reject]` N8 tests force the highlight strategy instead of producing it by a click — `zsRingFollowsInput` sets exactly that strategy; the unchosen-row lift is covered by the existing hover test.
  - `[maybe-false]` `[reject]` U5: inset variant and "radio group of radios" not asserted in the new test — the existing test (zs_segmented_test.dart:131-148) checks the radio semantics; settling it means a run with inset; if true it is low.
  - `[false]` `[reject]` U6 is shown with posted notifications, not a real failed AppKit entry — the ticket's note sets the detection as `WindowChromeHost`'s, which is what the XCTests drive.
  - `[false]` `[reject]` U1's "a visible highlight does not scroll" is tested for the select only — the menu and the select run the same `_reveal` in `ZsMenuPanel`.
  - `[false]` `[reject]` forwarding `role` reaches every core-based control that sets one — only segments set a role; the change is the intended one.

### 2026-12-06 — Review pass (follow-up; lenses plus a witness audit of the Witnesses entries)
- verdicts: 54 findings — high 0, medium 3, low 37, false 9, maybe-false 5
- findings:
  - (blind-hunter)
  - `[low]` `[reject]` a held radio still takes the arrow keys and a live group chooses the next option — carried: same claim as the first pass's row (criterion 14 lets the group's arrows act as from an enabled option).
  - `[low]` `[reject]` `_suspended` reads "focus on the root scope" as "app inactive"; an `unfocus()` to the root scope while active leaves a disabled control a Tab stop — needs an `unfocus` whose nearest scope is the root (each route has its own scope) on a disabled focused control; the lifecycle check adds a second input and changes the tests' helper.
  - `[low]` `[reject]` the kept-focus logic is written twice (core, radio) — developer-only; both copies are witnessed; merging them is a refactoring across two controls, not a direct correction.
  - `[medium]` `[patch]` a disabled segment does not get its focus back on resume: a rebuild while the focus is parked puts it under `ExcludeFocus` — fixed: `excludes` leaves disabled segments to the core; witness `zs_segmented_test` "a focused segment disabled gets its focus back when the app is active again", red `Expected: true Actual: <false>`.
  - `[low]` `[reject]` every enabled control is an `OpacityLayer` at full alpha — carried: comment corrected in the first pass, structural change rejected until measured.
  - `[low]` `[reject]` the 2 s failure check is not marked as a known limit — the limit and what settles it stand in frontmatter `deferred:` (two medium unverified entries); `WindowChromeHost` uses the same heuristic.
  - `[false]` `[reject]` the Swift success test leaves the toolbar hidden when an assertion fails — `continueAfterFailure` is not set in `RunnerTests`, so it stays true and the restoring post runs; the only throwing call (`XCTUnwrap`) comes before `willEnterFullScreen`.
  - `[low]` `[reject]` ⌥ blocks typeahead of ⌥-composed characters — carried (criterion 3 asks for ⌥W ignored).
  - `[low]` `[patch]` `_fullLine` compares only alpha and red — now `sameColor` on all four channels; resize-edge tests green.
  - `[false]` `[reject]` `_Inert` stands in only for the control's own action types, so an ancestor-resolved intent still runs — every core user's shortcuts map to an intent its own `actions` covers (disclosure, chip, select, slider, split divider, resize edge, project capsule, graph inspector); a new map per build only re-notifies `Actions`.
  - `[low]` `[patch]` `_reveal` names a function and a controller field — the function is now `_revealRow`.
  - `[low]` `[reject]` `_reveal` gives up silently on too few row keys — only `ZsSelect` passes `rowKeys`, built from the same entries; an assert would guard no state shown to occur.
  - `[low]` `[patch]` `_noop` sits between `_other` and its doc comment — moved above the comment.
  - `[maybe-false]` `[defer]` the macOS embedder may not map `SemanticsRole.tab` to an accessibility tab role — settled by the deferred VoiceOver listen or Accessibility Inspector; deferred (medium unverified).
  - (edge-case-hunter)
  - `[low]` `[reject]` ↩/Space on a focused disabled control goes back ignored and reaches an ancestor's shortcut (push sheet ↩) — before the change the control dropped its focus to the scope, where ↩ reached the same ancestor shortcut; the push sheet guards with `canPush` (tested); which keys reach a default button is 14.27's.
  - `[low]` `[reject]` focus parked on the root scope while the app is active keeps a disabled control a Tab stop — same as the blind hunter's `_suspended` row.
  - `[low]` `[reject]` a focus node swapped while the control is disabled and keeps focus stays focusable — no caller swaps a control's focus node while disabled; the guard adds a branch.
  - `[maybe-false]` `[defer]` a late `didEnterFullScreen` after the check restored leaves the toolbar shown — carried: already deferred (medium unverified).
  - `[maybe-false]` `[defer]` a late failure after the check saw `.fullScreen` goes undetected — carried: already deferred (medium unverified).
  - `[low]` `[reject]` ⌥-composed typeahead — carried.
  - `[low]` `[patch]` `_noop` doc comment — same fix as the blind hunter's row.
  - `[false]` `[reject]` shortcut-bearing controls rebuild their subtree when `FocusableActionDetector.enabled` flips — the detector keeps its `MouseRegion` under a `GlobalKey` (`_mouseRegionKey`, Flutter actions.dart), so `Actions`/`Shortcuts` coming and going reparents the subtree with its state.
  - `[low]` `[reject]` ancestor shortcuts run from a disabled focused control on ↩ — same as the first row of this lens.
  - `[low]` `[reject]` arrows on a held radio change the group's value — carried.
  - (verification-gap)
  - `[medium]` `[patch]` nothing pins an enabled control (core, radio row) at full opacity now that the dimming `Opacity` is always in the tree — the core test now checks 1 → `disabledOpacity` → 1, the radio test checks the disabled row at `disabledOpacity` and an enabled row at 1; red with `disabled &&` dropped from `dim` (`Expected: <1> Actual: <0.4>`) and with the row's opacity forced (`Expected: <1> Actual: <0.4>`).
  - `[maybe-false]` `[defer]` `ZsTextField` still drops a focus it has when disabled with a reason — carried: already deferred as a question for Ralph.
  - `[low]` `[reject]` Tab from a focused, chosen, disabled segment lands on the sibling that became the Tab stop — needs the chosen segment disabled while focused and others enabled; that sibling is the group's single Tab stop; changing traversal adds a branch.
  - `[low]` `[reject]` ⌥-composed typeahead — carried.
  - (witness-audit)
  - `[medium]` `[patch]` the radio's `FocusManager` listener has no witness (the resume test passes without it) — the radio resume test gains the core's second half (focus moved elsewhere while inactive: Shift-Tab skips the disabled radio); red with `manager.addListener(_focusChanged)` taken out, `Expected: true Actual: <false>`.
  - `[low]` `[patch]` the radio 14 test's "no pointer" cannot fail on the radio's own `IgnorePointer` — new "a focused bare radio disabled in a live group takes no click"; red with `ignoring: false`, `Expected: 'a' Actual: 'b'`.
  - `[low]` `[patch]` the held radio's checked state is never asserted — the matcher now has `hasCheckedState: true, isChecked: false`; red with the `checked:` override taken out.
  - `[low]` `[reject]` the segmented 14 test's "takes no key" cannot fail — the entry is listed for keeping the focus, which it witnesses; a disabled control's activation refusal is older (`_handleKey`), and the inert actions are witnessed in the core test.
  - `[low]` `[reject]` the checkbox and button 14 tests' "takes no key" cannot fail — same reason.
  - `[low]` `[patch]` U4's "with a reason" half passes without the change (the mouse tracker re-enters once the `IgnorePointer` goes) — the Witnesses entry now says only the half without a reason witnesses it.
  - `[low]` `[patch]` moving `_CoreSemantics` outermost is witnessed only indirectly ("Free" has no reason) — added `expect(soon.parent, track)`; red with the move taken back (Flutter's tab-bar role assertion and the parent mismatch).
  - `[false]` `[reject]` `_handleFocusChange`'s rebuild has no witness — the auditor's own reading: the core resume test's second half witnesses it.
  - `[low]` `[reject]` the text field's context menu (inactive close, typeahead, reveal) has no witness — it runs the same `ZsMenuPanel` code as the menu and select witnesses.
  - `[low]` `[patch]` the `was == false` guard (a panel built in an inactive window stays open) has no witness — new "a menu opened in a window that is not key stays open"; red with the guard taken out (`Found 0 widgets with text "New change"`).
  - `[maybe-false]` `[reject]` a control with a reason inside an outer `ZsTooltip` now reads the outer text as its semantics tooltip — if true low: needs such a caller; settle by finding one.
  - `[low]` `[reject]` the failure check's cancel on didExit and deinit is untested — carried.
  - (intent-alignment)
  - `[low]` `[reject]` U2 is shown through `ZsAppearance.inactive`, not the OS key state — carried.
  - `[low]` `[reject]` U3's test supplies the character and ⌘, is untested — carried; the engine-source check is in `## Auto Run Result`.
  - `[false]` `[reject]` U4b keeps two tree shapes through a `GlobalKey` — carried.
  - `[low]` `[reject]` the U4 tests do not assert the reason's tooltip, Tab or a running fade — the tooltip and Tab are covered by the older reason test and the criterion 14 test; a running fade is `State`, which the stateful-child witness covers.
  - `[low]` `[reject]` the always-present `Opacity` reaches app tests — carried; enabled controls are now pinned at 1 (verification-gap row).
  - `[low]` `[patch]` the disabled tab's parent is not asserted — same fix as the witness audit's U5 row; inset not re-asserted carried.
  - `[false]` `[reject]` U6 is shown with posted notifications — carried.
  - `[low]` `[reject]` N6 checks structure, not pixels or the tint layers; the catalogue uses a reason, the test `onPressed: null` — `ZsSurface` fades tint and sheen through the one `ZsFade` input; both paths make the core disabled; pixels are the deferred screenshot.
  - `[false]` `[reject]` criterion 9's run is only the catalogue use cases — the plan's Never list and R6-AC3 require that deferral.
  - `[low]` `[reject]` N8 forces the highlight strategy with no teardown — carried for the forcing; `useMacFocus`'s tearDown resets the strategy.
  - `[false]` `[reject]` the unchosen row's lift to `--text-muted` is not asserted — `zs_radio_test` "hovering an option's label lifts its radio's edge to --text-muted" asserts it.
  - `[low]` `[reject]` criterion 14's "takes no key" read as consuming the control's own keys — chosen because a declined arrow moved the focus away, against "keeps the focus".
  - `[false]` `[reject]` the push sheet test flips its expectation — that is criterion 14 / D9's behaviour.
  - `[low]` `[reject]` per-control 14 tests check less than the core test — carried.

## Design Notes

- **Disabled focus (14).** Flutter unfocuses a node whose `canRequestFocus` turns false, and `ExcludeFocus` does the same. So the core keeps `FocusableActionDetector` enabled while its node has focus (and rebuilds when that focus leaves, so a later Tab skips it), passes no `shortcuts`/`actions` while disabled, and the reason wrapper drops `ExcludeFocus`; `_handleKey` already refuses activation when not interactive. The radio needs the same idea around `RawRadio`: keep it enabled only while focused and disabled, and stop ↩/Space/tap from choosing it (a `Focus` with `onKeyEvent` above `RawRadio` sees the key before the app's `Shortcuts`).
- **One tree shape (U4b).** Always build the same widgets around the control (e.g. `ZsTooltip` that shows nothing without a reason, `IgnorePointer(ignoring: reason != null)`); if `ZsTooltip` cannot be inert, add the smallest flag it needs.
- **Scroll into view (U1).** Use the panel's own `ScrollPosition.ensureVisible`, not `Scrollable.ensureVisible`: the overlay inherits the anchor's ancestors, so the static call would also scroll a list the anchor sits in. Calling both alignment policies is a no-op for a visible row and covers ↓ wrapping to the top.
- **Inactive close (U2).** `onDismiss` is Esc's path (close with refocus), which is the decided focus result; the panel already inherits `ZsAppearance` through its `OverlayPortal`.
- **N6.** `ZsSurface` already fades content, filter and shadow from `ZsFade`; the only piece outside it is the ring, which the core dims on this path. No other control changes.
- **N7.** Reproduce first: the cause (portal → exit → enter restarting the delay) is inferred. Fix in `_EdgeDrag` so a release on the strip counts as an aged hover at once and `shown` does not drop for the frame before the mouse tracker's enter.

## Verification

**Commands:**
- `cd packages/zanshin_ui && flutter test` -- expected: all pass, new witnesses included.
- `cd app && flutter test` -- expected: all pass (app depends on `zanshin_ui`; core focus/hover/semantics changes reach it).
- `cargo make --allow-private test-ui-analyze` and `cargo make --allow-private test-dart-analyze` -- expected: no findings.
- `dart format --set-exit-if-changed .` in `packages/zanshin_ui` and `app` -- expected: no changes.
- `cargo make --allow-private test-runner` -- expected: RunnerTests pass, the U6 witnesses included.

**Manual checks (if no CLI):**
- Deferred to Ralph (no app runs here): catalogue Marionette run of the long select and the disabled large primary; VoiceOver on the Settings window's tabs.

**Verification notes (2026-12-06):**

Witnesses (test-first, seen red before the fix; paths under `packages/zanshin_ui/test/controls/` unless noted):
- U1 — `zs_menu_anchor_test` "a key move scrolls the highlighted row of a tall menu fully into view; ↩ activates it": red at reason "End to Item 39" (row not fully visible). `zs_select_test` "a key move scrolls the highlighted row fully into view; a visible one leaves the list; ↩ picks it": red at reason "End to remote-39".
- U2 — `zs_menu_anchor_test` "the menu and its submenu close when the window stops being key; focus is back on the opener": red, 'New change' still found after the inactive re-pump. `zs_select_test` "the list closes when its window stops being key; nothing is picked, focus is on the trigger": red, `ZsMenuPanel` still found.
- U3 — `zs_menu_anchor_test` "typeahead ignores a letter held with ⌘, ⌃ or ⌥, which reaches the app; W and ⇧W still jump": red at reason "Meta LeftW moves nothing".
- U4 — `zs_control_core_test` "hover comes back when the control is enabled again under a resting pointer, with or without a reason": red at reason "enabled again under the pointer". Only that half (no reason) witnesses the change; the half with a reason passes without it (the mouse tracker re-enters once the reason's `IgnorePointer` goes) and is a guard.
- U4b — `zs_control_core_test` "a disabled reason added and taken away keeps the painted child and its State": red, `Expected: <1> Actual: <3>` (reason "the child is not built anew").
- 14 — `zs_control_core_test` "a focused control disabled without/with a reason keeps its focus and ring, takes no key, and Tab moves on; an unfocused disabled one takes no focus": red at reason "it keeps the focus". `zs_segmented_test` "a focused segment disabled keeps its focus and ring and takes no key": red at "it keeps the focus". `zs_radio_test` "a focused radio disabled without/with a reason keeps its focus and ring and takes no key, pointer or activation": red at "it keeps the focus".
- 14, written after the core fix, run red with the fix taken back (`FocusableActionDetector(enabled: !disabled)` for one run), then put back: `zs_button_test` "a focused button disabled keeps its focus and ring and takes no key", `zs_split_button_test` "a focused label part disabled keeps its focus and takes no key", `zs_checkbox_test` "a focused box disabled keeps its focus and ring and takes no key", `zs_select_test` "a focused select disabled keeps its focus and opens on no key": all four red at `expect(…hasPrimaryFocus, isTrue)`, `Actual: <false>`.
- U5 — `zs_segmented_test` "VoiceOver: tabs are tabs with a selected state in a tab bar, not buttons; a disabled tab is a tab": red, `Expected: SemanticsRole.tab Actual: none`.
- N6 — `zs_button_test` "the disabled large primary keeps its glass blur and fades whole through ZsFade, its ring too": red, an `Opacity(0.4)` found as an ancestor of the `BackdropFilter`.
- N7 — `zs_resize_edge_test` "released over the strip the line stays at full alpha at once; released off it, it fades on --dur-hover": red at reason "16 ms after the release over the strip" (line alpha 0.609, fading).
- N8 — `zs_radio_test` "the chosen radio takes no hover from its row; its own circle hovered shows the veil": red at reason "the row is hovered, not the circle". "a bare radio shows its own hover in the alwaysTouch highlight mode": red (no hover look on the hovered circle); the alwaysTraditional variant passed before the fix (a guard).
- N9 — `zs_split_button_test` "quiet: the part with keyboard focus shows --text without a hover fill, the other --text-muted": red, label colour `textMuted`, reason "the focused label part".
- U6 — `app/macos/RunnerTests/RunnerTests.swift` `testAFailedFullScreenEntryRestoresTheToolbarAndTheOverlay`: red, "XCTAssertTrue failed - visible again after the failure check" and buttons alpha `[1,1,1]` ≠ `[0,0,0]` "the overlay back after the failure check". `testASuccessfulFullScreenEntryKeepsTheToolbarAndTheOverlayHidden` passed before the fix: a guard against an over-eager check, not a witness.
- Review fix, inert key — `zs_control_core_test` "a focused control's own key, disabled, reaches neither the app's shortcut nor moves the focus": red, `Expected: (1, 0) Actual: (1, 1)` (the outer shortcut ran).
- Review fix, focus on resume — `zs_control_core_test` "a focused control disabled gets its focus back when the app is active again": red, `Expected: true Actual: <false>` after resume. Its second half (the focus went elsewhere while inactive: the disabled control takes none) was red with the `FocusManager` listener taken out for one run. `zs_radio_test` "a focused radio disabled gets its focus back when the app is active again": red, `Expected: true Actual: <false>`.
- Review fix, coverage of existing behaviour: `zs_radio_test` "a focused radio disabled is no Tab stop once the focus left it" was red at "Shift-Tab skips the disabled radio" with the radio's focus listener taken out for one run. `zs_slider_test` "a focused slider given a disabled reason keeps its focus and takes no key" was red, `Actual: [51.0, 100.0]`, with the inert-action mapping taken out for one run. The new ↓ focus assertion in `zs_select_test` passed against the declining `_Inert` too, because the test host binds no app arrow shortcut; the core test above is the witness for that fix.
- Follow-up review fix, segment focus on resume — `zs_segmented_test` "a focused segment disabled gets its focus back when the app is active again" (rebuilt while the focus is parked): red, `Expected: true Actual: <false>`, before the `excludes` change.
- Follow-up review, witnesses for existing changes (each red with that change taken back for one run, then put back):
  - Radio parked-focus listener — `zs_radio_test` "a focused radio disabled gets its focus back when the app is active again", second half: red at "Shift-Tab skips the disabled radio", `Expected: true Actual: <false>`, with `manager.addListener(_focusChanged)` taken out.
  - Radio's own `IgnorePointer` while held — `zs_radio_test` "a focused bare radio disabled in a live group takes no click": red, `Expected: 'a' Actual: 'b'`, with `ignoring: false`.
  - Held radio's checked state — `zs_radio_test` "a focused radio disabled with/without a reason …": red at the semantics matcher (`hasCheckedState`) with the `checked:` override taken out.
  - `_CoreSemantics` outermost — `zs_segmented_test` "VoiceOver: tabs are tabs …", `expect(soon.parent, track)`: red with the reason's tooltip put back outside the node (Flutter's tab-bar role assertion and the parent mismatch).
  - Panel close only on a false → true change — `zs_menu_anchor_test` "a menu opened in a window that is not key stays open": red, `Found 0 widgets with text "New change"`, with `was == false` taken out.
  - Dimming `Opacity` at 1 while enabled — `zs_control_core_test` "a disabled control lies at --disabled-opacity; enabled, at full opacity": red, `Expected: <1> Actual: <0.4>`, with `disabled &&` dropped from `dim`. `zs_radio_test` "a disabled option sits at .4 and carries its reason": red, `Expected: <1> Actual: <0.4>`, with the row's opacity forced to `disabledOpacity`.
- Follow-up review, no behaviour change: `_reveal` → `_revealRow` (rename), `_noop` moved above a doc comment, `_fullLine` compares all four channels (stricter matcher, green).

Checks run (all after the last code change unless noted):
- `cd packages/zanshin_ui && flutter test` — 560 passed.
- `cd app && flutter test` — 3331 passed, 32 skipped. A first run failed 3 tests that encoded the old behaviour (`push_sheet_test` focus leaving a disabled Push; two `projects_window_test` cases reading the nearest `Opacity`); adapted as noted above, then green.
- `cargo make --allow-private test-ui-analyze` — 0 findings (17 fixed on the way: member order, long `build` methods, `unawaited`, type annotations).
- `cargo make --allow-private test-dart-analyze` — 0 findings.
- `dart format --set-exit-if-changed .` in `packages/zanshin_ui` (139 files) and `app` (392 files) — 0 changed.
- `cargo make --allow-private test-runner` — 17 XCTests passed, U6 included (run after the Swift change; no Swift change since).
- After the review fixes, only the touched files' tests ran (the full runs above are from before them):
  - `flutter test` in `packages/zanshin_ui` for the core, radio, slider, select, segmented, button, checkbox and split-button tests: all green.
  - `app/test/features/sync/push_sheet_test.dart` (the changed test) and `app/test/widgetbook/catalogue_smoke_test.dart`: green.
  - `test-ui-analyze` and `test-dart-analyze`: 0 findings. `dart format` in `packages/zanshin_ui`: 0 changed.
  - `test-runner` was not run again: the Swift change is a doc comment only.
- Orchestrator's re-run after the review fixes (2026-12-06): `flutter test` in `packages/zanshin_ui` — 565 passed; `flutter test` in `app` — 3331 passed, 32 skipped; `test-ui-analyze` and `test-dart-analyze` — 0 findings; `dart format --set-exit-if-changed .` in both — 0 changed; `cargo make --allow-private test-runner` — 17 XCTests passed.
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`. No Rust, schema or FFI change.
- Follow-up review pass (2026-12-06), after its last code change:
  - `cd packages/zanshin_ui && flutter test` — 568 passed.
  - `cd app && flutter test` — 3331 passed, 32 skipped (app depends on `zanshin_ui`; no app file changed).
  - `cargo make --allow-private test-ui-analyze` — 0 findings.
  - `dart format --set-exit-if-changed packages/zanshin_ui` — 0 changed (one file formatted on the first run, then clean).
  - Not run: `test-dart-analyze` (no `app` file changed), `test-runner` (no Swift change), and by the gate rule `cargo make test`, `test-full`, `coverage`.

## Auto Run Result

Status: built

**Summary.** All eleven findings (U1–U6, N6–N9) and criterion 14 reproduced in a witness that drives the control and are fixed where the defect is: menu/select key moves scroll the row into view, menus close when the window stops being key, typeahead ignores ⌘/⌃/⌥, hover returns on enable, a disabled reason keeps the control's state, tabs read as tabs, a failed full-screen entry restores the project window's chrome, the disabled large primary keeps its blur, the resize line stays after a release on the strip, radio hover follows the circle, split-button parts brighten on focus, and a disabled control keeps (and gets back after an app switch) the focus it has without taking keys.

**Files changed.**
- `packages/zanshin_ui/lib/src/controls/zs_control_core.dart` — hover re-sync, GlobalKey-kept subtree, focus kept while disabled (also across app deactivation), inert key-consuming actions, `role` forwarded, `dimThroughFade`.
- `packages/zanshin_ui/lib/src/controls/zs_focus_ring.dart` — `opacity` input for the fade path.
- `packages/zanshin_ui/lib/src/controls/zs_button.dart` — large primary dims through `ZsFade` (`_glass` getter).
- `packages/zanshin_ui/lib/src/controls/zs_menu_panel.dart` — scroll-into-view, close on inactive, modifier-free typeahead.
- `packages/zanshin_ui/lib/src/controls/zs_segmented.dart` — tab / tabBar roles; a focused disabled segment keeps focus.
- `packages/zanshin_ui/lib/src/controls/zs_radio.dart`, `zs_radio_group.dart` — own hover, row hover only for an unchosen radio, held focus while disabled.
- `packages/zanshin_ui/lib/src/controls/zs_resize_edge.dart` — release over the strip keeps the line.
- `packages/zanshin_ui/lib/src/controls/zs_split_button.dart` — focus lights the part's text.
- `app/macos/Runner/MainWindowChrome.swift`, `app/macos/RunnerTests/RunnerTests.swift` — failed-entry check and its XCTests.
- `app/widgetbook/over_busy_canvas.dart`, `app/widgetbook/folders/controls.dart`, `app/widgetbook/folders/materials.dart` — shared busy backdrop; "Large primary over glass" and "Long list" use cases.
- Tests: `packages/zanshin_ui/test/controls/*` (witnesses), `test/helpers/controls.dart` (`suspendFocusWhileInactive`), `app/test/features/sync/push_sheet_test.dart` and `app/test/features/projects/projects_window_test.dart` (adapted to the new behaviour).

**Review findings.** 35 findings (high 0, medium 6, low 17, false 5, maybe-false 7). Patched: the inert action now consumes the key (medium), focus restored after app deactivation in the core and the radio (medium), slider and radio Tab-stop tests added (medium, low), catalogue use case now the primary variant (medium), push-sheet test reason and ↩ check, Swift doc comment, `_glass` getter, Opacity comment (low). Deferred: two unverified full-screen timing cases (medium, unverified) and the text field's disabled focus as a question for Ralph. Rejected with reasons in the Review Triage Log: ⌥-composed typeahead, arrows on a held radio/segment, Opacity at 1 in app tests, icon-button focus brightening, ring opacity assert, radio rebuilds, menu head on Home, extra N6 tests, and the intent auditor's descriptive divergences.

**Follow-up review recommended (first pass): true.** Four medium entries were patched (counts: high 0, medium 4, low 4). Unverified risk: the focus kept by a disabled control across macOS app deactivation is shown only under `FocusLifecyclePolicy.suspendAndRestore` in tests; whether the running app restores it (and whether the inert key-consuming actions block nothing the app needs) is not yet seen in the app.

**Follow-up review pass (2026-12-06).** Five reviewers: blind hunter, edge-case hunter, verification gap, intent alignment, and a witness audit that read each Witnesses entry against its test. 54 findings (high 0, medium 3, low 37, false 9, maybe-false 5).
- Patched (medium 3, low 8): a disabled segment now gets its focus back on resume (`zs_segmented.dart` `excludes`; the one production behaviour change of this pass, witness seen red); enabled controls and radio rows pinned at full opacity; the radio's parked-focus listener, its own `IgnorePointer` and its held checked state now have witnesses that fail without them; the disabled tab's parent asserted; a menu opened in an inactive window stays open (witness for the `was == false` guard); the U4 Witnesses entry now says only its half without a reason witnesses the change; `_reveal` → `_revealRow`; `_noop` doc comment; `_fullLine` compares all channels.
- Deferred: the macOS embedder's mapping of `SemanticsRole.tab` (medium unverified, settled by the deferred VoiceOver listen). Carried deferrals unchanged.
- Rejected with reasons in the Review Triage Log: the root-scope parking heuristic, the duplicated kept-focus logic, ↩ reaching ancestor shortcuts from a disabled control, the focus-node swap, the vacuous "takes no key" halves of the segmented, checkbox and button tests (listed for the focus, which they witness), the Tab from a disabled chosen segment, the context menu's missing copy of the panel witnesses, and the carried rows.
- Files changed in this pass: `packages/zanshin_ui/lib/src/controls/zs_segmented.dart` (disabled segments left to the core), `zs_menu_panel.dart` (rename); tests `zs_segmented_test`, `zs_radio_test`, `zs_control_core_test`, `zs_menu_anchor_test`, `zs_resize_edge_test`.
- Follow-up review recommended: false (follow-up pass, no high patched). Patched counts: high 0, medium 3, low 8.

**Residual risks.** The catalogue Marionette run and the VoiceOver listen are Ralph's (deferred). Every core-based control now carries an `Opacity` at 1 (a repaint boundary) while enabled; not measured.

- All eleven findings and criterion 14 reproduced in a test and are fixed; none was skipped.
- U3: the ⌘ case reproduces. The macOS engine (`FlutterEmbedderKeyResponder.mm`, `getEventString(event.characters)`) reports ⌘W with character "w", so the panel's typeahead took it; ⌃W reports "\u0017" and ⌥W "∑", which the witness also sends.
- U4: the path without a reason reproduced too (hover did not come back on enable), not only the reason path.
- N7: the inferred cause held: the cursor portal hides the strip from the mouse tracker for the drag, and the enter after release restarts the delay while the line fades.
- U6: `testFullScreenHidesTheToolbar` failed in a run where the new failed-entry witness was still red: toolbars that share an identifier share their visibility, so a hidden toolbar leaks into the next test. The successful-entry test therefore posts `didExitFullScreen` at its end.
- Deferred to Ralph (frontmatter `deferred:`): the criterion 9 Marionette run and screenshot in the catalogue, and the criterion 6 VoiceOver listen to the Settings tabs.
