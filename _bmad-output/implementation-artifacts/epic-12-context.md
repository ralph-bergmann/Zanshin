# Epic 12 Context: The new lint rules — inject_lints and DCM

<!-- Generated from planning artifacts. Regenerate with compile-epic-context if planning docs change. -->

## Goal

Two rule sets were added to `linter/flutter.yaml`, which all six Flutter packages (`app`, `zanshin_ui`, `zanshin_settings`, `zanshin_shell`, `zanshin_shell_macos`, `zanshin_shell_platform_interface`) include: Ralph's analyzer plugin `inject_lints` (rules in `/Users/ralph.bergmann/development/projects/privat/lints/README.md`) and a `dcm:` rule list. The gate has been red since then. This epic refactors the code until both `dart analyze` and `dcm analyze` are clean, using `// ignore:` only in the accepted exceptional cases, and finally adds a DCM step to the gate so the findings do not come back. `packages/zanshin_core` uses `linter/dart.yaml` and is out of scope.

## Stories

- Story 12.1: The lint config fixed; the members sorted; the small DCM rules
- Story 12.2: Repeated calls in a variable — `prefer-moving-to-variable`
- Story 12.3: The widget rules in the app's frame, shell, home, bookmarks, sync and undo timeline; the DI rules
- Story 12.4: The widget rules in Projects and Settings
- Story 12.5: The widget rules in the graph, part 1 — canvas, minimap and graph chrome
- Story 12.6: The widget rules in the graph, part 2 — inspector, search, jj log Configurations and the sheets
- Story 12.7: The widget rules in `zanshin_ui` and `zanshin_shell`, without DI
- Story 12.8: The widget rules in the catalogue and the app's tests
- Story 12.9a: States refactored, controllers decoupled — `zanshin_ui` and `zanshin_shell`
- Story 12.9b: States refactored, controllers decoupled — `app`, the catalogue and the app's tests
- Story 12.9: One public widget per file, each file named after its first class; DCM in the gate

## Requirements & Constraints

- **No change of behaviour.** The stories move code. Nothing a user sees and nothing a test asserts changes. Existing tests change only where a symbol is renamed or a file moves. A story that touches a window checks it in the running catalogue with Marionette (`zanshinCatalogue.open`) before it is done.
- **Finding ownership.** 12.1 and 12.2 own their rules in every file. 12.3–12.8 own every finding left in their files: the plugin rules, `prefer-extracting-callbacks` and `always-remove-listener`. 12.9 owns the file-structure rules (`prefer_single_widget_per_file`, `prefer-match-file-name`) everywhere; 12.3–12.8 add no new finding of them. A story leaves no finding it owns.
- **Ignores.** Every `// ignore:` / `// ignore_for_file:` names the rule and gives the reason in the same comment (`prefer-commenting-analyzer-ignores`). Accepted reasons only: Flutter needs a `State` (a `vsync`, a `FocusNode`, a text/scroll/animation controller); a test harness widget drives the widget under test through `setState`; a test component needs several entry points (`prefer_single_entry_point`); a subcomponent module's provider scopes a singleton to that subcomponent (`prefer_inject_over_provides`); a render-object argument Flutter fixes for the render object's life (`consistent-update-render-object`); the catalogue's stand-in for a generated `ViewModelFactory` (`avoid_manual_view_model_builder`). Any other ignore is a question for Ralph, asked with a proposal.
- **Refactor where possible (Ralph, 2026-11-21).** A `State` kept without an accepted reason is refactored away (12.9a, 12.9b): into a controller or `ValueNotifier` its owner creates, a view model, or the shared hover/press builder from 12.9a. Public API changes of `zanshin_ui` widgets are allowed; their callers follow in the same story. A `State` stays only where removing it would change behaviour; it keeps its WHY ignore and the story lists it.
- **Verification between stories.** The gate stays red until 12.8 is done. Inside a `/story-loop`, stories use targeted checks and the full gate runs once at the end. Outside a loop, a story checks: `dart analyze` and `dcm analyze` of the packages it touches report none of its owned findings, and `flutter test` of those packages is green. 12.9 ends with a green `cargo make test-full`.
- **Analyze one package at a time.** A combined `dart analyze` over several packages drops `app`'s plugin findings (cause unknown). The gate runs per package.
- In tests, a repeated call after a `pump`, an `await` or a state change reads a new value; it stays a new call in a second variable named for the new state (`rectBefore` / `rectAfter`). A test that passes only because a call repeats goes to Ralph as a finding and stays unchanged.

## Technical Decisions

- **DCM findings count** and DCM joins the gate: `dcm analyze --fatal-style --fatal-warnings` per Flutter package next to its `dart analyze` step in `Makefile.toml`, with `cargo xtask gate-plan` (`crates/xtask/src/tasks/gate_plan.rs`) mapping each package's paths and `linter/flutter.yaml` to that step (12.9).
- **`prefer-static-class` is gone**; it contradicts `avoid_classes_with_only_static_members`. Top-level functions stay.
- **DCM's `member-ordering` and `prefer-single-widget-per-file` are gone** (Ralph's DCM plan ignores rule options; `dcm fix` needs a plan Ralph will not buy). They live on as `inject_lints/member_ordering` and `inject_lints/prefer_single_widget_per_file`. `sort_constructors_first` stays active.
- **`member_ordering` order:** constructors (unnamed first), static members, fields, getters/setters, then in a widget or `State` the lifecycle methods (`createState`, `initState`, `didChangeDependencies`, `didUpdateWidget`, `dispose`), `build`, then other methods. `dart fix` cannot apply plugin fixes; the bulk tool is `dart run /Users/ralph.bergmann/development/projects/privat/lints/bin/sort_members.dart <package dirs>` from the repo root, then `dart format`. Review moved blocks for comments that described a neighbour.
- **`prefer_single_widget_per_file`** counts public widgets only, excluding `@visibleForTesting`. A widget only its file uses becomes private; any other gets its own file.
- **App widget pattern:** a `StatelessWidget` gets its state from a view model through an injected `ViewModelFactory` (inject.dart / inject_flutter); no widget methods besides lifecycle methods. A build helper becomes a widget of its own. `prefer-extracting-callbacks` and `avoid_widget_methods` are both satisfied by tear-offs of view-model or controller methods (`onPressed: model.save`).
- **DI rules:** widgets flagged by `prefer_injected_widget` get `@assistedInject`; a `@provides` flagged by `prefer_inject_over_provides` becomes an `@inject` class unless it scopes a singleton to the project subcomponent (`project_scope.dart`), which keeps a reasoned ignore.
- **`zanshin_ui` (and `zanshin_shell`) have no inject.dart** and get none: logic and interaction state (hover, press, open, selection) move into a `ChangeNotifier` controller the widget creates and disposes itself; a `State` stays only where Flutter needs one, with a reasoned ignore. No change to a control's look or keyboard behaviour; its public API may change in 12.9a.
- **Controllers stay decoupled from the view (Ralph, 2026-11-21; project-context.md § Code Quality & Style Rules).** A controller or view model never holds its widget, the widget's `State` or a `BuildContext` (a `TickerProvider` interface is fine). Changing inputs arrive as call arguments or as a `Listenable` the parent owns; the widget's own callbacks are wired in `build`; turning data into what the view shows stays in the view (a private widget or a top-level function). 12.3–12.8 broke this in about 50 controllers (`_menu.capsule = widget` in `didUpdateWidget`, `_XController(this._state)`, kept `BuildContext` fields); 12.9a and 12.9b fix them.
- **`prefer-moving-to-variable` does not apply to tests (Ralph, 2026-11-21).** The DCM config excludes test files from it, and its ignores in test files go (12.9). Its ignores outside tests stay.
- **No topic dividers inside a class `member_ordering` sorts (Ralph, 2026-11-21).** Dividers between top-level declarations stay; 12.9 removes the stranded ones.
- **Catalogue demos:** a demo that drives an app view model gets it through an injected `ViewModelFactory`; a demo that only flips a page-local state may keep its `State` with a reasoned ignore when a view model would read worse, and such ignores are listed in the story for Ralph's review.
- **Architecture limits:** the frame (`app/lib/src/app/`) is imported by no feature, and feature folders import each other without a cycle (`app/test/architecture/layers_test.dart`). Types of another package are built by functions, not constructors of that package's types.
- Already done on `main`: the lint config fix (plugin `diagnostics` as a map, duplicate rule removed, options indented), several builder functions turned into constructors or getters, `ListModel` with `.bookmark`/`.tag` factories (qualifiers `bookmarkListModel`/`tagListModel`), and `ListRailItem` / `UndoTimelineRailItem` subclasses of `ShellRailItem`; the member sort (commits `2a7e2481`, `2a4e7734`) may also already be in.

## UX & Interaction Patterns

- Nothing visible changes. Marionette checks per story: 12.3 menu bar, floating shell with a toast, bookmarks panel, push sheet, undo timeline; 12.4 Projects window (tree, drag and drop, filter) and every Settings tab; 12.5 graph scroll, zoom, select, drag, card menu, minimap, gap legend; 12.6 inspector (files, diff, split layout), graph search with its menu, jj log Configurations window, move sheet; 12.7 catalogue control pages in Paper and Night; 12.8 every catalogue folder.
- Marionette matches by identifier or text, never coordinates, and cannot hover.

## Cross-Story Dependencies

- Order: 12.1 → 12.2 → 12.3–12.7 (any order) → 12.8 → 12.9a → 12.9b → 12.9.
- 12.9a precedes 12.9b because 12.9b builds on its `zanshin_ui` changes (the `ZsMenuController` as a `Listenable`, the hover/press builder). Both precede 12.9 so that files are split and renamed once, after the refactor.
- 12.2 precedes the refactors because it touches nearly every test file.
- 12.6 takes any file under `app/lib/src/features/graph/` still holding a finding after 12.5.
- 12.8 follows 12.3–12.7 because the demos show their refactored widgets.
- 12.9 runs last because 12.3–12.8 split widgets and create files; it also updates `CLAUDE.md` and `_bmad-output/project-context.md` to name the DCM gate step. 12.1's `glass_profile.dart` → `glass_profile_test.dart` rename updates `docs/perf/glass-profile-2026-11-02.md`.
- DI architecture follows Stories 11.24 and 11.25; the Zs control library follows decisions 16.1 and 16.3.
