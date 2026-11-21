# Epic 12 Context: The new lint rules — inject_lints and DCM

<!-- Generated from planning artifacts. Regenerate with compile-epic-context if planning docs change. -->

## Goal

Two rule sets were added to `linter/flutter.yaml`, which all six Flutter packages (`app`, `zanshin_ui`, `zanshin_settings`, `zanshin_shell`, `zanshin_shell_macos`, `zanshin_shell_platform_interface`) include: Ralph's analyzer plugin `inject_lints` (rules in `/Users/ralph.bergmann/development/projects/privat/lints/README.md`) and a `dcm:` rule list. This epic refactors the code until both `dart analyze` and `dcm analyze` are clean, with `// ignore:` only for accepted reasons. Stories 12.1–12.8 cleared the findings; 12.9a and 12.9b then undo the shortcuts they took (kept `State`s, controllers coupled to their widget), and 12.9 fixes the file-structure rules and adds DCM to the gate so the findings do not come back. `packages/zanshin_core` uses `linter/dart.yaml` and is out of scope.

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
- Story 12.10: Leftovers of the Epic 12 check — drop-target callbacks, click focus in lists, remotes after an outside change

## Requirements & Constraints

- **No change of behaviour.** The stories move code. Nothing a user sees and nothing a test asserts changes: no change of look, keys, semantics identifiers or keyboard behaviour. Existing tests change only where a symbol is renamed or a file moves. A story that touches a window checks it in the running catalogue with Marionette (`zanshinCatalogue.open`) before it is done.
- **Finding ownership.** 12.1 and 12.2 own their rules in every file; 12.3–12.8 own every finding left in their files (plugin rules, `prefer-extracting-callbacks`, `always-remove-listener`); 12.9 owns the file-structure rules (`prefer_single_widget_per_file`, `prefer-match-file-name`) everywhere. A story leaves no finding it owns and adds none of another story's rules.
- **Ignores.** Every `// ignore:` / `// ignore_for_file:` names the rule and gives the reason in the same comment. Accepted reasons only: Flutter needs a `State` (a `vsync`, a `FocusNode`, a text/scroll/animation controller); a test harness widget drives the widget under test through `setState`; a test component needs several entry points (`prefer_single_entry_point`); a subcomponent module's provider scopes a singleton to that subcomponent (`prefer_inject_over_provides`); a render-object argument Flutter fixes for the render object's life (`consistent-update-render-object`); the catalogue's stand-in for a generated `ViewModelFactory` (`avoid_manual_view_model_builder`). Any other ignore is a question for Ralph, asked with a proposal.
- **Refactor where possible.** A `State` kept without an accepted reason is refactored away: into a controller or `ValueNotifier` its owner creates, a view model, or the shared hover/press builder in `zanshin_ui`. A `State` stays only where removing it would change behaviour (example: `InspectorCheckReveal`, where one shared notifier would reset every pane); it keeps its WHY ignore and the story lists it. Public API changes of `zanshin_ui` widgets are allowed; their callers in `app` follow in the same story.
- **Test probes.** A stateful test probe (`_FocusProbe`, `_Probe`, `TestCard`) is rewritten stateless where the test still checks the same thing, reading elements instead of `State`s (no counting of `initState`s).
- **Witness for 12.9a/12.9b:** no controller or view model has a field of type `Widget`, `State` or `BuildContext`, and no `State` copies `widget` into a controller — checked with a search whose command the spec records. Every `avoid_stateful_widget` / `avoid-unnecessary-stateful-widgets` ignore left names an accepted reason or is listed as a behaviour-preserving exception.
- **Verification.** Inside a `/story-loop`, stories use targeted checks and the full gate runs once at the end. Outside a loop: `dart analyze` and `dcm analyze` of the touched packages report nothing new and `flutter test` of those packages is green. 12.9 ends with a green `cargo make test-full`.
- **Analyze one package at a time.** A combined `dart analyze` over several packages drops `app`'s plugin findings (cause unknown).

## Technical Decisions

- **Controllers stay decoupled from the view** (project-context.md § Code Quality & Style Rules). A controller or view model holds state and logic only; it never holds its widget, the widget's `State` or a `BuildContext` (a Flutter interface such as `TickerProvider` is fine). Why: holding the widget forces the `State` to copy `widget` in on every `didUpdateWidget`, and a kept `BuildContext` looks things up after the element is gone. Changing inputs arrive as call arguments (`opened(ShellScope.maybeOf(context))`) or as a `Listenable` the parent owns; lookups happen in the widget; flags that stand in for `mounted` go. The widget's own callbacks (`onOpen`, `onSelected`) are wired in `build`, never stored in the controller, where they go stale. Turning data into what the view shows (menu entries, rows) stays in the view: a private widget or a top-level function. 12.3–12.8 broke this in about 50 controllers (`_XController(this._state)`, `_menu.capsule = widget`, kept `BuildContext` fields).
- **Shared hover/press builder** (`zanshin_ui`, 12.9a): hands `hovered` and `pressed` to a builder and ends them when its element leaves the tree. Its own `State` is the one that remains, with a WHY ignore (a `MouseRegion` that leaves the tree reports no exit).
- **`zanshin_ui` and `zanshin_shell` have no inject.dart** and get none: interaction state lives in a `ChangeNotifier` controller the widget creates and disposes.
- **App widget pattern:** a `StatelessWidget` gets its state from a view model through an injected `ViewModelFactory` (inject.dart / inject_flutter); no widget methods besides lifecycle methods; a build helper becomes a widget of its own. `prefer-extracting-callbacks` and `avoid_widget_methods` are both met by tear-offs (`onPressed: model.save`). Widgets flagged by `prefer_injected_widget` get `@assistedInject`.
- **Catalogue demos:** a demo that drives an app view model gets it through an injected `ViewModelFactory` (`catalogueViewModelFactory` stands in for a generated one); a demo that only flips page-local state may keep its `State` with a reasoned ignore when a view model would read worse, listed for Ralph.
- **Rule set:** `prefer-static-class` and DCM's `member-ordering` / `prefer-single-widget-per-file` are off (DCM's plan ignores rule options). Ordering is `inject_lints/member_ordering`: constructors (unnamed first), static members, fields, getters/setters, in a widget or `State` the lifecycle methods (`createState`, `initState`, `didChangeDependencies`, `didUpdateWidget`, `dispose`), `build`, then other methods. Bulk fix: `dart run /Users/ralph.bergmann/development/projects/privat/lints/bin/sort_members.dart <package dirs>` from the repo root, then `dart format`. `inject_lints/prefer_single_widget_per_file` counts public widgets only, excluding `@visibleForTesting`; a widget only its file uses becomes private, any other gets its own file.
- **No topic dividers** (`// ---- name ----`) inside a class `member_ordering` sorts; dividers between top-level declarations stay. 12.9 removes the stranded ones.
- **`prefer-moving-to-variable` does not apply to tests:** the DCM config excludes test files from it and its test-file ignores go (12.9); its ignores outside tests stay.
- **DCM in the gate (12.9):** `dcm analyze --fatal-style --fatal-warnings` per Flutter package next to its `dart analyze` step in `Makefile.toml`; `cargo xtask gate-plan` (`crates/xtask/src/tasks/gate_plan.rs`) maps each package's paths and `linter/flutter.yaml` to it.
- **Architecture limits:** the frame (`app/lib/src/app/`) is imported by no feature, and feature folders import each other without a cycle (`app/test/architecture/layers_test.dart`).
- **Out of scope:** the `inject_lints` rule that will report widget/`State`/`BuildContext` fields in controllers follows after this epic, together with the two planned `assistedInject` rules.

## UX & Interaction Patterns

- Nothing visible changes. Remaining Marionette checks: 12.9a the catalogue's control pages (states matrix, menus, select, text field, disclosure, split divider, tooltips) in Paper and Night; 12.9b shell, bookmarks, push sheet, Projects, Settings, graph canvas and card menu, inspector, search, file masks and move sheet.
- Marionette matches by key, identifier or text, never coordinates, and cannot hover.

## Cross-Story Dependencies

- Order: 12.1 → 12.2 → 12.3–12.7 (any order) → 12.8 → 12.9a → 12.9b → 12.9 → 12.10. 12.1–12.9 are done.
- 12.9a depends on 12.7 and 12.8, and precedes 12.9b because 12.9b builds on its `zanshin_ui` changes: `ZsMenuController` as a `ChangeNotifier` that owns the `MenuController`, reports `isOpen` and reports the close when the anchor leaves the tree while open (12.9b's `ProjectCapsule` needs exactly that), and the hover/press builder (12.9b's `_CollapseButton`, `_ClearButton`, `_ListItem`, `_MaskRow`).
- The `State`s to refactor and the proposed refactor for each are in the deferred-work.md sections "Surfaced in Story 12.3"–"12.8".
- 12.9 runs last so that files are split and renamed once, after the refactors; it also updates `CLAUDE.md` and `_bmad-output/project-context.md` to name the DCM gate step.
- DI architecture follows Stories 11.24 and 11.25; the Zs control library follows decisions 16.1 and 16.3.
