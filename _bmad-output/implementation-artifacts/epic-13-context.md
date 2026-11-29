# Epic 13 Context: All code follows the lint rules

<!-- Generated from planning artifacts. Regenerate with compile-epic-context if planning docs change. -->

## Goal

Until 2026-11-26 the gate failed only on lint findings in code changed after a cut-off commit; older code kept its findings. Ralph wants all code to follow the rules, with an `// ignore:` or an `exclude` entry only as an exception. The exemption is gone (`ZANSHIN_LINT_SINCE` and the `git blame` step of `cargo xtask dart-analyze` were removed), so the `*-analyze` steps fail on every finding and the gate is red until this epic is done. This epic clears the 1,893 findings (`dart analyze --plugins` from the repo root, 2026-11-29) in the seven Dart packages (`app`, `zanshin_core`, `zanshin_ui`, `zanshin_settings`, `zanshin_shell`, `zanshin_shell_macos`, `zanshin_shell_platform_interface`) by moving code, and ends with a green `cargo make test-full`.

## Stories

- Story 13.1: Members sorted; the small rules
- Story 13.2: Typedefs for callbacks
- Story 13.3: Repeated expressions in a variable — `prefer_moving_to_variable`
- Story 13.4: Widgets — disposed instances, private members, no widget helpers, injected classes
- Story 13.5: Files named after their first type — `prefer_match_file_name`
- Story 13.6: Smaller functions in `zanshin_core`
- Story 13.7: Smaller functions in `zanshin_ui`
- Story 13.8: Smaller functions in the graph, part 1 — inspector, search, jj log Configurations, card menu, sheets
- Story 13.9: Smaller functions in the graph, part 2 — canvas, cards, edges, gaps, minimap
- Story 13.10: Smaller functions in the other app features
- Story 13.11: Smaller functions in the app's tests and the catalogue; the gate green

## Requirements & Constraints

- **No change of behaviour.** The stories move code. Nothing a user sees and nothing a test asserts changes: no change of look, keys, semantics identifiers, keyboard behaviour or a control's API. Existing tests change only where a symbol is renamed or a file moves, or where 13.4 adds a `dispose`. Test counts stay the same.
- **Finding ownership.** 13.1–13.5 own their rules in every file. 13.6–13.11 own the three size rules (`avoid_long_functions`, `avoid_high_cognitive_complexity`, `avoid_high_cyclomatic_complexity`) in their files; 13.11 also owns any finding left over. A story leaves no finding it owns and adds no finding of any rule, because the gate counts them all.
- **Ignores.** Every `// ignore:` / `// ignore_for_file:` names the rule (`extra_lints/<rule>`) and gives the reason in the same comment. Accepted reasons: Flutter needs a `State` (a `vsync`, a `FocusNode`, a text/scroll/animation controller); a test harness drives the widget under test through `setState`; a test component needs several entry points; a subcomponent module's provider scopes a singleton; a render-object argument fixed for the render object's life; the catalogue's stand-in for a generated `ViewModelFactory`; a `zanshin_core` FFI file of adapters for several verbs keeps its descriptive name (file-level `prefer_match_file_name` ignore, Story 13.5). Any other ignore is a question for Ralph, asked with a proposal. Each story lists every ignore it adds.
- **Verification.** Inside a `/story-loop`, stories check with targeted runs and the full gate runs once at the end (a loop that should end green runs the whole epic). Outside a loop a story checks: `cargo make --allow-private test-<pkg>-analyze` for each touched package lists none of the findings it owns, and `flutter test` / `dart test` of those packages is green. 13.11 ends with `dart analyze --plugins` clean in all seven packages and a green `cargo make test-full`.
- **`[UI]` stories** (13.4, 13.7–13.10) check the windows they touch in the running catalogue with Marionette (`zanshinCatalogue.open`), and say so. Marionette matches by key, identifier or text and cannot hover.

## Technical Decisions

- **Rule sources.** The root `analysis_options.yaml` is the workspace's one rule file and loads two analyzer plugins: `inject_lints` (DI rules, incl. `member_ordering`) and `extra_lints` (Ralph's checkout at `../lints`; rules documented in its README). DCM is gone. Every `extra_lints` rule reports a warning, not an info. A rule is turned off for a folder only through its `exclude` list in the root file.
- **Rule options (decision 13.c).** Every `test/` and `integration_test/` folder is excluded from `avoid_returning_widgets`, `prefer_moving_to_variable` and `prefer_match_file_name`. `prefer_moving_to_variable` also skips `app/widgetbook/` and the targets `ZsType` and `widget`. `prefer_match_file_name` also skips `app/widgetbook/folders/` and `app/lib/main.dart`. `avoid_undisposed_instances` still applies to tests: `addTearDown(x.dispose)` fixes a finding. Every folder holds at most one public widget per file (`prefer_single_widget_per_file`) — relevant when a refactor extracts widgets.
- **Member order (13.1).** Bulk fix with the lints repo's `bin/sort_members.dart`, then `dart format`. No topic dividers inside a sorted class; dividers between top-level declarations stay.
- **Function types (13.2, convention of 2026-11-29, binding for all later code).** A function type gets its own public, `///`-documented typedef written on the generic Flutter one (`typedef OpenUrl = AsyncValueSetter<Uri>;`) when it is an inject.dart binding key, the same callback meaning used in more than one file, or part of a package's public contract beyond one widget parameter. A one-site callback keeps Flutter's generic typedef (`final VoidCallback onTap;`). A private typedef never just renames a Flutter typedef. `zanshin_core` has no Flutter and keeps its shared set in `lib/src/void_callback.dart`.
- **Moving to a variable (13.3).** A value a callback reads later, or one that changes between two reads, stays a new read: a second variable named for the new state, or an ignore with its reason.
- **Widget rules (13.4).** Dispose an instance where its owner is disposed. A public member of a widget or `State` becomes private or moves to its controller. A helper returning a widget becomes a widget of its own. An injected class built by hand comes from the graph (`@assistedInject`, as in Story 12.3).
- **File names (13.5).** Per `zanshin_core` file: move the named type to the top, rename the file after the type its family centres on, or keep a descriptive adapter-file name with the file-level ignore. Imports, exports, generated inject code, docs, spikes and planning docs follow a rename.
- **How to shrink a function (13.6–13.11).** In a widget, extract widgets, not methods. Elsewhere, extract private functions or methods with names that say what they do. A controller or view model stays decoupled from its view: it never holds its widget, its `State` or a `BuildContext`; inputs arrive as call arguments or a parent-owned `Listenable`; the widget's own callbacks are wired in `build`; turning data into what the view shows stays in the view. Layout code keeps its output (layout tests and recorded layouts unchanged); no change to the layout algorithm, painting or scroll performance. A token table that cannot shrink without losing its overview is a question for Ralph, with a proposal.
- **App structure** (from Epic 12): an app `StatelessWidget` gets state from a view model through an injected `ViewModelFactory`; `zanshin_ui` and `zanshin_shell` have no inject.dart and use a `ChangeNotifier` controller the widget creates and disposes. The frame (`app/lib/src/app/`) is imported by no feature, and features import each other without a cycle (`app/test/architecture/layers_test.dart`).

## UX & Interaction Patterns

- Nothing visible changes. Marionette checks: 13.4 the segmented control, a toast, the stack popover, the menu bar, every Settings tab and the undo timeline's operation changes; 13.7 the catalogue's control and material pages in Paper and Night; 13.8 inspector, graph search, jj log Configurations, card menu, move sheet, file masks; 13.9 graph scroll, zoom, select, drag, stacks, gaps, minimap; 13.10 Settings, Projects, push sheet, undo timeline, bookmarks, floating shell; 13.11 every catalogue folder.

## Cross-Story Dependencies

- Order: 13.1 → 13.2 → 13.3 → 13.4 → 13.5 → 13.6–13.10 (any order) → 13.11. The mechanical stories run one after another because each touches many files; the size refactors work on the sorted, renamed code; 13.11 comes last because the app's tests and the catalogue use the refactored code.
- 13.5 renamed many `zanshin_core` files (for example `ffi/bookmarks.dart` → `bookmark.dart`, `ffi/graph.dart` → `graph_topology_view.dart`, `worker/isolate.dart` → `zanshin_worker.dart`); older planning notes may still cite the old names.
- 13.8 and 13.9 split `app/lib/src/features/graph/`: 13.8 owns the files it names (inspector, search, revset configs, diff views, card menu, move sheet, toasts, file masks), 13.9 owns every other file in that folder. 13.10 owns `app/lib` outside the graph.
- Builds on Epic 12 (the first member sort in 12.1, `prefer_moving_to_variable` in 12.2, the widget and DI rules in 12.3, file structure in 12.9).
