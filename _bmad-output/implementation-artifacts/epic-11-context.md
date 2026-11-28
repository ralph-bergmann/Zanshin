# Epic 11 Context: Floating app shell (Flutter UI)

<!-- Generated from planning artifacts. Regenerate with compile-epic-context if planning docs change. -->

## Goal

Build everything around the commit graph that is not the graph itself, so a user launches Zanshin, picks or adds a project and works in one window where the graph fills the space and every control floats above it on glass islands: the design-system foundation and glass material, the `zanshin_ui` package with the Zs controls and the Widgetbook catalogue, the floating overlay host, the native chrome, real windows for Projects, Settings and jj log Configurations, the menu bar, projects and switching, sync (Fetch, Push, the remote-change poll), the Undo Timeline, l10n-readiness, and follow-ups that keep the shell honest to jj. Stories 11.0–11.30 are done (11.30: the push preview names the commits sign-on-push signs and skips, setting a tag warns about commits it leaves unsigned, a toast with jj warnings stays). The open stories (11.31–11.36) come from Ralph's feedback of 2026-11-26 and make the shell easier to read and harder to miss: dialogs stop blurring the graph and can be moved (Push becomes a window, names open in a popover at the card), dialog windows open on the project window's display, tooltips get user-set timing and explain the command they name, Push stops asking about tracking for new bookmarks, and toasts take their tone colour, stay when they carry warnings or errors, and stack. Claude builds the UI (scope change 2026-10-14); Ralph accompanies and reviews.

## Stories

- Story 11.0: Record the scope change in the canonical rules
- Story 11.1: Design-system foundation — tokens, type, metrics, motion, theme, fonts, icons, DS parity test
- Story 11.2: Glass material primitives
- Story 11.3: Floating overlay host — top bar, rail, pinned panels, insets, calm scrolling
- Story 11.4: Window chrome for the floating layout
- Story 11.5: Projects — registry, project capsule, Project menu, switching
- Story 11.6: Projects dialog on real data (now the Projects window)
- Story 11.7: Settings window — General and Project tabs
- Story 11.8: Sync — Fetch, Push, the remote-change poll, the upstream badge
- Story 11.9: Undo Timeline panel
- Story 11.10: Retire the docked mock UI
- Story 11.11: Zs control library, Widgetbook catalogue, shared Marionette configuration
- Story 11.12: Window foundation — dialog windows, chrome kinds, frames, per-window roots
- Story 11.13: Menu bar and shortcuts
- Story 11.14: The `zanshin_ui` package
- Story 11.15: Projects window — deselect, group naming and menu, New group…, drag ghost
- Story 11.16: l10n-ready — strings into ARB files (English only)
- Story 11.17: Menu bar state — checkmarks and greyed window items via a native channel
- Story 11.18: Remote management in Settings — add, rename, remove, set URL
- Story 11.19: Edit the config file — the GUI split of `jj config edit`
- Story 11.20: Density with an effect — spacing tokens per density (plus Zoom)
- Story 11.21: Immutable commits page — untracked remote refs by tracking state
- Story 11.22: Push help for Git switchers — fix-it actions, plain explanations, post-conversion tracking hint
- Story 11.23: jj 0.47 follow-ups
- Story 11.24: Dart architecture, part 1 — dead DI out, every symbol in its layer, no import cycles between the app's folders
- Story 11.25: Dart architecture, part 2 — one composition root, a linear boot
- Story 11.26: The top bar keeps 12 pt to the window edge, like every other side
- Story 11.27: The traffic lights hold still on hover and follow the zoom; the top bar keeps 12 × zoom
- Story 11.28: View › Enter Full Screen reads "Exit Full Screen" in full screen; Minimize and Zoom grey there
- Story 11.29: A refused fetch, push or project open shows jj's hints
- Story 11.30: Sign-on-push warns before commits stay unsigned — the push preview, setting a tag, toasts with warnings
- Story 11.31: Dialogs you can move and see past — no blur, Push in a dialog window, names in a popover at the card
- Story 11.32: Tooltips — show and hide timing set in Settings; a file row's tooltip only when its name is cut
- Story 11.33: Dialog windows open on the project window's display — they keep only their size
- Story 11.34: Push without thinking about tracking — new bookmarks just push; a row asks only when the remote has a different bookmark of that name
- Story 11.35: Tooltips that name a command say first what it does
- Story 11.36: Toasts you notice — tone colours, warnings and errors stay and stack, Undo only for the current operation

## Requirements & Constraints

- **Done** = `cargo make test` green from the repo root, plus a check of the running app or catalogue through Marionette (widget tests alone don't count; UI changes are compared with the DS cards in Paper and Night). Native chrome changes also need a native screenshot (the CGWindowList probe), since Marionette screenshots show only the Flutter layer. The coverage ratchet is Rust-only, so each story's named witnesses are the Dart and native safety net; `[UI/bridge]` stories add Rust tests for new bridge reads. The native XCTests (`app/macos/RunnerTests`) run in the gate step `test-runner` whenever `app/macos/` changes; by hand: `cargo make --allow-private test-runner`.
- **CLI parity:** repo-side effects behave like the pinned jj (v0.47.0); Zanshin may warn earlier than the CLI but never changes what a push signs, tracks or sends. The UI never composes jj operations; it pre-fills parameters from the effective config and passes them explicitly. A jj command in UI text is real, shown in full with the change id, shell-quoted. jj's own text and hints stay verbatim and unlocalized; Zanshin's explanations hang off kinds and data the bridge sends over FlatBuffers, never off parsed jj text, and jj-lib decides immutability, signing and ancestry.
- **jj's hints** arrive on `ZanshinFfiException.hints`; where an error reaches the user each hint shows on its own line under the context.
- **Tooltip rule:** a tooltip on a control that runs a jj command starts with one plain sentence about what happens to the user's work (naming the Git term where a Git user would look for it), then the command in `ZsTooltip.cmd`; never the label again, never a command or flag alone. A disabled control keeps its reason as the sentence.
- **Strings** go through ARB (`app/lib/l10n/app_en.arb`, `packages/zanshin_ui/lib/l10n/zs_en.arb`; `flutter gen-l10n` after edits); jj's verbatim words are marked `// l10n-ignore: <reason>`; every window root registers `zanshinLocalizationsDelegates`.
- **Tests:** app tests never call a jj config verb for real; real-cdylib widget tests wrap worker and watcher I/O in `tester.runAsync`.
- Epic 11 surfaces carry their own VoiceOver semantics. No telemetry or analytics.

## Technical Decisions

- **Packages:** `packages/zanshin_ui` holds tokens, materials, DS icons and Zs controls and never depends on `zanshin_core`, `zanshin_settings`, `inject_*` or the app; app-level values (for example tooltip timing) reach it through the theme the app builds. The app imports only `package:zanshin_ui/zanshin_ui.dart` and `package:zanshin_core/zanshin_core.dart`; a `[UI/bridge]` story adds the types it consumes to the core library's `show` list.
- **App layout:** features in `app/lib/src/features/<name>/` (graph, shell, projects, settings, sync, undo_timeline, window); the app's frame (boot, window coordinator, project window content root, menu bar) in `app/lib/src/app/`, next to the DI wiring. Nothing under `features/` imports `app/`, and no two feature folders import each other (guard test in `app/test/architecture/`). Features open windows through `AppWindowActionsScope`. Catalogue in `app/widgetbook/`; tests mirror under `app/test/`.
- **DI:** `MainComponent` is the one composition root; everything below arrives through constructors — no `attach()`, setters or late wiring. Pre-graph values enter through a module constructor, so every entry point stays synchronous. Own classes take `@inject`; modules bind interfaces, third-party types and pre-graph values; runtime parameters use assisted injection; per-window view models come from `ViewModelFactory`. Tests use a test component over the production modules plus a test module with fakes.
- **Windows:** one project window (min 880 × 560; another project switches it in place); Projects (start window; closing it quits) and Settings are parentless dialog windows at normal level; jj log Configurations is its own window (min 820 × 460) floating above the project window. Push becomes a non-modal dialog window of its project window, built like jj log Configurations (one per project window, min 560 × 360). The project window restores size and position; dialog (`secondary` chrome) windows restore only their size and open centred over the project window on its display (`WindowFrameStore`). Each window root carries a key.
- **Sheets:** only the delete confirmations (`ZsConfirmDialog`) stay modal sheets; the scrim dims without blur (`ZsElevation.scrimBlur` null, `--scrim-blur: none` in the DS token file, kept equal by the DS parity test). Name verbs and Move existing here… open in a popover anchored at the card's chip or the Bookmarks row.
- **Toasts:** `ShellToasts` (`app/lib/src/features/shell/shell_toasts.dart`) and `ZsToast` (`packages/zanshin_ui`). Success and refusals hide after the hold time; toasts with jj warnings and errors stay (`ShellToastEntry.stays`, set at every `toastWithWarnings` site since 11.30). Today a newer toast still replaces the shown one; 11.36 builds the stack, so a newer toast never replaces one that stays.
- **Chrome geometry:** the top bar sits 12 × zoom from the top; the traffic lights' centre line is `tlMidY × zoom` (34 at 100 %), sent from Dart. Never move a button inside its own frame notification; correct in `TrafficLightOverlayView.layout()` and a `beforeWaiting` run-loop observer.
- **Menu state:** after every build `AppMenuBar` sends `zanshin/menu_state` `apply` (checkmarks by title, `enabled` and `titles` by selector); a test that builds `AppMenuModel` installs a `RecordingShell` first.
- **Design rules:** the DS (`_bmad-output/implementation-artifacts/design_system/`) is the reference — its tokens and CSS win over its prose and cards, and a decision recorded in the epic wins over the DS. The feedback stories 11.31, 11.34 and 11.36 build to the Feedback Study (`design/Feedback Study.html`, sync #35), already in the DS. A geometry or token change updates the DS too, with a DESIGN-SYSTEM-SYNC entry. Own Zs controls on widgets-layer primitives; Material types only from `package:material_ui`. Selection, focus and flash use the accent role; gold means @ and the one primary action; reduce motion by property.
- **Icons:** SVGs precompiled into a boot-loaded `IconRegistry`, provided per window root; widget tests load the registry in a shared `setUpAll` (`tester.runAsync`).
- **Tooling:** Widgetbook 3.25.0 (pinned exactly); `marionette_flutter` ^0.7.0 with one shared `MarionetteConfiguration`, matching by Semantics identifier or text, never coordinates.

## UX & Interaction Patterns

- The graph fills the window; controls float on glass islands, each 12 × zoom pt from the window edge on every side. Dialogs must not hide the graph while the user names or places something.
- ⌘W on the project window closes the project and shows Projects; unsaved jj log Configurations ask "Discard changes?" first.
- Popovers: ↩ confirms (a small primary button does the same), Esc or a click outside cancels. Sheets: a click beside does nothing; Esc and Cancel cancel. No hover is painted in a non-key window.
- Menu bar in Title Case; the Change menu targets the selection, else @, and names it ("Abandon @").
- Undo in three places (toast, ⌘Z for Zanshin's own latest operation while it is current, Undo Timeline); a toast's Undo also shows only while its operation is current; every undo ends in the toast "Undid ‹action› · Redo".
- Push: "As jj git push" stays exactly bare `jj git push`; a new bookmark ticks and pushes with `--bookmark`, no Track step; a tracking decision appears only when the remote has an untracked bookmark of the same name.

## Cross-Story Dependencies

- 11.0–11.30 are done; 11.31–11.36 are open, each depending only on done stories, in any order.
- 11.36 takes over 11.30 item 3: the staying part is built, the stack ("N more", "Dismiss all", same-kind replacement) is 11.36's.
- 11.34's "Rename mine…" uses 11.31's name popover; 11.34 and 11.31 pair in either order. 11.33's rule covers Push once 11.31 makes it a window.
- 11.35 leaves the Push sheet's bulk-chip tooltips to 11.34; 11.32 and 11.35 both touch `ZsTooltip`.
- Epic 10 keeps everything graph-semantic (View capsule contents, search, Configurations content, Bookmarks panel, @ pill, inspector, minimap, toast texts) and plugs into 11.3's slots. Backend verbs come from Epic 9.
