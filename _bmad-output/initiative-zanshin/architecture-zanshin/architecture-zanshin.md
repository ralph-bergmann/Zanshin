---
title: "Zanshin architecture"
template: arch-spine
status: final
created: 2026-05-15
updated: 2026-12-19
sources:
  - docs/adr/0001-ffi-data-transport-flatbuffers.md
  - docs/adr/0002-repository-state-model-warm-loader-reload-per-operation.md
  - docs/adr/0003-jj-operation-api-surface.md
  - _bmad-output/project-context.md
---

# Zanshin architecture

The parts of Zanshin, who may call whom, and the decisions that every change must keep. How to write code is in
[`project-context.md`](../../project-context.md). The reasons and the evidence for decisions are in
[`docs/adr/`](../../../docs/adr/).

## Table of Contents

- [Context and inherited invariants](#context-and-inherited-invariants)
- [Design paradigm and boundaries](#design-paradigm-and-boundaries): the parts, what each holds and may use
- [Invariants and decisions](#invariants-and-decisions): AD-1 to AD-14
- [Consistency conventions](#consistency-conventions)
- [Stack](#stack)
- [Structural seed and operations](#structural-seed-and-operations): how a verb runs
- [Contract index](#contract-index)
- [Capability map](#capability-map): where each area of the app is
- [Explicitly deferred decisions](#explicitly-deferred-decisions)

## Context and inherited invariants

- Goals and requirements are in the [initiative](../initiative-zanshin.md) and the
  [PRD](../prd-zanshin/prd-zanshin.md). When one of them contradicts this document, say so (`project-context.md`,
  "Standing documents").
- Every part inherits the rules on the platform and on breaking changes (`project-context.md`, "Scope") and the rules on
  data loss, telemetry and licences (`project-context.md`, "Critical Don't-Miss Rules").

## Design paradigm and boundaries

Zanshin is jj's command line, short the CLI, with windows in place of the terminal. The Rust side offers jj's commands
as typed calls. The Dart side shows what jj has on disk and runs those calls. The repository on disk is the only truth
(AD-2). When jj writes a new operation, a watcher says so, and the Dart side reads again. Most reads take a snapshot
first. So a file that the user saved shows with the next read, at the latest when the project window becomes active
again.

```mermaid
flowchart TD
  subgraph app["app"]
    frame["frame"] --> features["features"]
  end
  subgraph packages["packages"]
    ui["zanshin_ui"] --> settings["zanshin_settings"]
    ui --> shell["zanshin_shell"]
    core["zanshin_core"]
  end
  runner["macOS Runner, in Swift"] <-.->|"channels"| app
  app --> packages
  core -->|"C functions"| ffi["zanshin-ffi"]
  ffi -.->|"events"| core
  ffi --> jj["zanshin-jj"]
  jj --> lib["jj-lib, parts of jj-cli"]
```

| Part | Holds | May use |
|---|---|---|
| `app/lib/src/app/` | The frame: start, menu bar, open windows, quitting | Features, Dart packages, macOS Runner |
| `app/lib/src/features/` | One folder per area, such as `graph` | Dart packages, other features without a cycle |
| `app/lib/src/features/window/` | What all windows share | As above, and the macOS Runner |
| `app/macos/Runner/` | The start of the app, style, position, size and order of its windows, the menu states that Flutter cannot set, the context-menu key, the splash window. Its list of installed fonts is an older exception | Its `zanshin/…` channels to Dart |
| `packages/zanshin_ui` | Controls, their texts, design tokens, icons | `zanshin_settings`, `zanshin_shell` |
| `packages/zanshin_settings` | What Zanshin remembers for the user (AD-14) | No other part |
| `packages/zanshin_shell*`, three packages | More of AppKit: appearance, window dragging, full screen, dropped folders, the folder panel, Reveal in Finder. A new service of macOS belongs here, not in the Runner | No other part |
| `packages/zanshin_core` | The worker isolate, the typed API, the layout of the graph. Pure Dart | `zanshin-ffi` |
| `crates/zanshin-ffi` | The C functions, the envelope, handles, the watcher, the log | `zanshin-jj` |
| `crates/zanshin-jj` | jj's commands and reads as typed Rust | jj-lib, parts of jj-cli |
| `crates/zanshin-mcp` | An empty program that goes away (AD-6) | No other part |
| `crates/zanshin-parity`, `test-helpers`, `xtask` | The parity oracle, fixtures, tools. They never ship | Every crate, also jj's |

The frame and the features share the files directly in `app/lib/src/`, such as `links.dart`, and the folder `l10n/`
beside them. `app/widgetbook/` is the catalogue, which shows the app's widgets with stand-ins.

## Invariants and decisions

Every change must keep them. Where older code differs, follow the decision, not the code. A new decision gets the next
number here, and an ADR only when its reasons need room.

### AD-1 — One form per kind of value across the FFI

- **Binds:** `crates/zanshin-ffi`, `packages/zanshin_core/lib/src/ffi/`
- **Prevents:** Functions that report a failure in different ways, or a second wire format beside the first.
- **Rule:**
  - A fixed scalar must cross as a plain C value, a single string as a C string, everything composite as one FlatBuffers
    buffer. No JSON on this wire.
  - Beside the handle, a call may take one plain value or C string that is always present. Every other call must put all
    its arguments into one request table. Only `zanshin_log` may take more: its level and two C strings.
  - A function that can fail must return the `Envelope` of `schemas/envelope.fbs`, also when its result is a scalar or a
    string. One that cannot fail may return its plain value. Only the log drops a failure, because nobody could be told.
  - No panic may cross. A function that returns the envelope turns it into the error `internal.panic`. The others return
    nothing, 0 or false.
- **Why:** The buffer is smaller and faster than JSON, and the generated code finds most wrong shapes when it compiles.
  ([ADR-0001](../../../docs/adr/0001-ffi-data-transport-flatbuffers.md))

### AD-2 — jj's repository on disk is the only state

- **Binds:** all
- **Prevents:** A view that shows an old state of the repository, and a verb that acts on one.
- **Rule:**
  - jj's operation log on disk is the only truth about a repository. A handle is an opened workspace with its watcher,
    and it must not keep an operation, a view or a commit.
  - It keeps jj-lib's `Workspace`, its Git folder and Git config, and the settings read from jj's config. At its
    start, a call must check those of them that it uses, and load them again when their files changed. What
    `Workspace` knows of the working copy has no such check. It is fresh only after the call has locked the working
    copy, as a snapshot does.
  - A call must load the newest operation first, through `load_head` or `reload_head` in `snapshot.rs`, never through
    a `load_at_head` of jj-lib's. A test finds the one of `Workspace`, but not the one of `RepoLoader`.
  - A call must take a snapshot first exactly when the CLI's command does. It must take jj's `git_import_export.lock`
    exactly where the CLI takes it, and wait for it. A call without a jj command must say in its comment whether it
    takes a snapshot.
  - One exception: a call that adds to a graph already shown must answer at the operation of that graph, without a
    snapshot. Its caller names the operation. Today these calls are `commit_contents`, `revset_counts` and
    `find_changes`.
  - The other exceptions are calls that need no operation, and those where the CLI starts from another one, such as
    `workspace_update_stale`.
  - One call returns the whole graph, never a slice of it, because a commit's lane depends on rows above and below it.
    What its cards show comes page by page.
  - Rust may keep a value of the repository across calls only when its key is commit or tree ids alone and computing it
    reads neither the operation nor any config, as in `copy_cache.rs` (Ralph, 2026-11-28).
  - Dart may keep what it read at an operation, under the id of that operation. What it read from jj's config it must
    read again when `configWrites` reports a write of Zanshin's own (AD-13), and when its window becomes active, because
    the config may have changed outside Zanshin, such as with `jj config set` (Ralph, 2026-12-18).
  - Rust owns each handle as a `Box`, and `zanshin_repo_close` ends it. Only one isolate at a time may use its pointer
    (Ralph, 2026-12-04): the worker, or the helper isolate that the worker gave it to. So there must be no lock around a
    handle. The rest of Dart works with a number. Several handles may be open at once, as while the user switches
    projects. The safety net for a handle or a buffer that nobody gave back is in `project-context.md`, "FFI",
    "Finalizers".
  - The CLI may work on the same repository at the same time. Zanshin must not talk to it or lock it out. jj's own locks
    protect a write, and the watcher (AD-5) brings the news.
- **Why:** Loading is cheap, and state kept in memory is where other tools show old data.
  ([ADR-0002](../../../docs/adr/0002-repository-state-model-warm-loader-reload-per-operation.md))

### AD-3 — One schema defines the wire

- **Binds:** `schemas/`, `crates/zanshin-ffi`, `packages/zanshin_core`
- **Prevents:** Two sides that read the same bytes differently.
- **Rule:**
  - `schemas/envelope.fbs` is the only definition of what a buffer holds. Both sides must build and read buffers through
    the code that `flatc` makes from it, and Rust must verify a buffer that comes from Dart.
  - One exception: `graph_topology_view.dart` reads the long lists of `GraphTopology`, and `data` in `Envelope`, by
    field number. A change that moves a field of one of these tables must change the numbers there too.
- **Why:** The file answers every question about a field, for people and for agents.
  ([ADR-0001](../../../docs/adr/0001-ffi-data-transport-flatbuffers.md))

### AD-4 — One worker isolate makes the calls into Rust

- **Binds:** `packages/zanshin_core`, and everything in the app that reads or changes a repository
- **Prevents:** A call that freezes the UI, and two calls on one handle at once.
- **Rule:**
  - The app starts one worker isolate when it boots and keeps it until it quits. Every call into Rust must run there or
    on a helper isolate that the worker starts. Only a function that takes no handle and reads no file may be called
    from anywhere, such as the log, the version and the diagnostics.
  - The UI must send a `WorkerCommand`, the sealed type of all commands. A buffer that Rust wrote goes back as it is.
    The graph's topology and layout are large, so they cross as `TransferableTypedData`. Events and progress share one
    port, apart from the answers.
  - A call that uses the network must run in a helper isolate of its own. So must `fix`, whose tools can take any time.
    Each returns a `NetworkOperation`, which can be cancelled. Those of fetch and clone also report progress.
  - While a fetch, push or `fix` runs, later commands for its handle must wait, in their order. The check for remote
    changes opens the repository a second time. So only a fetch, a `fix`, the next check, the close and what was sent
    after one of these wait for it.
- **Why:** The UI stays free, and the calls on a repository keep their order without a lock.
  ([ADR-0001](../../../docs/adr/0001-ffi-data-transport-flatbuffers.md),
  [ADR-0002](../../../docs/adr/0002-repository-state-model-warm-loader-reload-per-operation.md))

### AD-5 — The watcher only says that something changed

- **Binds:** `watcher.rs` and `events.rs` in `crates/zanshin-ffi`, and every view of the open project
- **Prevents:** A view that misses a change the CLI made, and a view that takes its data from an event.
- **Rule:**
  - Each handle has one watcher, on the folder of jj's operation heads and on its workspace's
    `.jj/working_copy/checkout`. It must look up that folder through `.jj/repo`, which in a secondary workspace is a
    file with a path in it. It must run before the open returns, else the open fails.
  - A newer event of a kind replaces the one that still waits. The watcher's thread must never wait and never panic.
  - An event names its handle and says what kind of thing changed. A listener must not use the paths in it as data.
  - After a new operation, a view must read again (AD-2). It must learn of the operation from `GraphViewModel`, so that
    it shows the same state as the graph. It reads again when the graph lands at another operation, and when the graph
    loads again after a failure. Beside `GraphViewModel`, only `ProjectSession` and the Undo Timeline listen to the
    events.
  - Zanshin's own reads change `checkout` too. So its event must lead to a read only while the working copy is stale, or
    once after the watcher had failed.
  - The watcher goes on by itself when its folder is moved away and comes back. Add no reset beside it.
- **Why:** Only the last state matters for a view, and only a fresh read shows it.
  ([ADR-0002](../../../docs/adr/0002-repository-state-model-warm-loader-reload-per-operation.md))

### AD-6 — One MCP process serves one repository (given up)

- **Binds:** nothing. The number stays, because ADR-0001 and ADR-0002 cite it.
- **Prevents:** Work on a server that nobody plans.
- **Rule:** Zanshin has no MCP server (Ralph, 2026-12-18). No change may prepare one.

### AD-7 — One version, and no promise before 1.0

- **Binds:** all crates, the C functions, the schema
- **Prevents:** Crates of different versions, and old forms kept for callers that do not exist.
- **Rule:** All crates share the version in `[workspace.package]` of the root `Cargo.toml`. Until 1.0, the C functions
  and the schema are no promise to anybody outside, so they change in place. No crate may be published on crates.io.
- **Why:** In one repository with one team, separate versions only cost work.

### AD-8 — `zanshin-jj` offers jj's commands, not jj-lib's building blocks

- **Binds:** `crates/zanshin-jj`, `crates/zanshin-ffi`, `packages/zanshin_core`
- **Prevents:** Half a command that runs in Dart, and a verb that acts differently from the CLI.
- **Rule:**
  - A verb is a call that changes something, as one jj command does. It must be one typed call with the parameters of
    that command, and do all that the command does: snapshot, checks, transaction, rewriting of descendants, operation.
    No step of it may run in Dart. An option that no view offers may be missing. The verb then acts like the command
    without that option.
  - Where the user decides in the middle of a command, it is two calls, such as a read and a write for `jj config edit`.
    A verb that takes picked files or parts must take them as a finished tree, which `Repo::select_tree` makes. When
    they no longer fit the commit, the call must refuse with `jj.stale_selection`.
  - What jj's commands share in `cli_util` must be in `zanshin-jj` once, not in each verb.
  - A read that crosses the FFI must be a typed call too. `Repo::eval_revset` and `Repo::walk_graph`, which show a
    visitor one commit after the other, are for tests, the parity oracle and benchmarks.
  - How close a verb must stay to the CLI is in `project-context.md`, "zanshin-jj".
- **Why:** A command runs from its snapshot to its new operation without a break. The objects of jj-lib that it needs
  borrow from each other, hold a lock or belong to an open transaction, so they cannot cross the FFI.
  ([ADR-0003](../../../docs/adr/0003-jj-operation-api-surface.md))

### AD-9 — Dependencies point one way

- **Binds:** all
- **Prevents:** Cycles between parts, and views that only a real repository can test.
- **Rule:**
  - Of Zanshin's own parts, each may use only those that its row in the table above names.
  - A feature must not import the frame, and features must not import each other in a cycle.
    `app/test/architecture/layers_test.dart` checks both.
  - A feature may use the types of `zanshin_core` directly. It must call the core only through an interface of its own,
    such as `GraphSource` or `RemoteSync`, or through a function that it is given. Tests and the catalogue put a
    stand-in there.
  - Only these may call `RepoHandle` or `ZanshinWorker`: the adapters behind the interfaces, the inject.dart modules
    that wire them, `project_scope.dart`, and the frame when it starts and quits.

### AD-10 — Controllers hold state and logic, widgets draw

- **Binds:** `app/lib/src/`, `packages/zanshin_ui`
- **Prevents:** Callbacks from an older build, lookups through a dead element, and repositories that share an object.
- **Rule:** (the first four points: Ralph, 2026-11-21)
  - A controller or view model must hold state and logic only. It must never hold its widget, the widget's `State` or a
    `BuildContext`. An interface of Flutter's, such as `TickerProvider`, is fine.
  - What changes must reach a controller or view model as an argument of a call, or as a `Listenable` that its parent
    owns.
  - A controller must never store a callback of its widget. The widget wires it in `build`.
  - Turning data into what the view shows, such as menu entries or rows, must stay in the view, in a private widget or a
    top-level function.
  - Three more ways are fine. One model may give another a function that reads the current value, but a widget may not
    give one to a model. A widget may wire its callback once, with a closure that reads `widget` each time it runs. A
    model may work out which rows a list has, as plain data.
  - inject.dart makes what outlives one view. Only what the start needs earlier exists before it: `ZanshinWindowHost`,
    and `AppWindows`, the settings store, the icons and the worker, which `BootModule` hands in. `MainComponent`
    (`app/lib/main.dart`) holds what lives as long as the app. `ProjectComponent` (`project_scope.dart`) makes a new set
    for each open project, and `ProjectScope` disposes it. The `State` of a view or window must make and dispose what
    lives only as long as it, directly or through a `ViewModelFactory`. A model may make and dispose a model that
    belongs to it, as `SyncModel` does with `PushSheetModel`.
  - State must be a `ChangeNotifier` or `ValueNotifier` of Flutter's, never a package for state.
- **Why:** A controller that holds its widget needs a `State` that copies each new widget into it. A stored callback
  goes stale when the parent rebuilds.

### AD-11 — Every window goes through `AppWindows`

- **Binds:** `app/lib/src/features/window/`, the frame, and every feature that shows a window or a dialog
- **Prevents:** The same window twice, text lost on closing, and an app that ends too early or never.
- **Rule:**
  - `AppWindows` must hold every window that Zanshin opens itself under a key and never open a key twice. Only the splash
    window has no key. There is one project window, whichever project it shows. `AppWindows` does not hold the panels of
    macOS, the About panel and the folder panel. A rule for every window of the app must also cover them, in the macOS
    Runner.
  - Only the frame may open a window that is not a dialog. A feature asks for it through `AppWindowActions`.
  - A feature may open a dialog itself, but only through `ZsSheet`, which gives it a window of its own over the window
    it belongs to. When it may open is a design rule: the card `ConfirmDialog.prompt.md`, "When a dialog may open"
    (Ralph, 2026-12-15).
  - A text that takes work to write, such as a description or jj's config file, must have a close guard in `AppWindows`.
    Closing the project, switching it and everything else that ends the app must ask the guards. In every window but the
    project window, the red button and ⌘W run only the window's close handler (`setCloseHandler`), so that handler must
    ask the same question. A short field, such as a name or an address, needs neither.
  - Running work that the user started, such as a push or a clone, must be a `LeaveOperation` of `LeaveSheetModel`, the
    app's one leave guard. Add no second one.
  - The app ends when neither the project window nor the Projects window is open. No other window keeps it alive.
  - The content of a window must be under a `ZanshinWindowRoot`, which gives it theme, texts, zoom and icons. Only the
    splash window and the page after a failed start go without.

### AD-12 — Texts come from ARB files

- **Binds:** `app/lib/`, `packages/zanshin_ui/lib/`
- **Prevents:** Texts that a change of wording misses, and an app that cannot be translated later.
- **Rule:**
  - Zanshin speaks only English. Still, every text that its Dart code shows or speaks must be in an ARB file, also
    tooltips, VoiceOver labels and window titles. A pure symbol such as `·` is no text. Texts of the app belong in
    `app/lib/l10n/app_en.arb`, texts of the controls in `packages/zanshin_ui/lib/l10n/zs_en.arb`.
  - Texts from elsewhere are shown as they are: the words of jj and Git, the errors of our crates, of Dart and of macOS,
    and the menu entries that macOS provides (`MainMenu.xib`). A toast and its row in Notifications may leave out or sum
    up lines of jj's only where the card `Toast.prompt.md` says so. Dates get their form from `intl`.

### AD-13 — Each kind of change has one runner

- **Binds:** every feature that changes something
- **Prevents:** A verb that a view runs on its own, without its toast, its Undo or the reload after it.
- **Rule:** A view must not run a verb by itself. It must hand it to the runner of its kind. The runner or a listener of
  it, such as `GraphToasts`, sees to the toast, the Undo and the reload. A kind of change without a row here needs a
  decision first.

  | What changes | Runner |
  |---|---|
  | Changes, bookmarks, tags, ignore rules, Undo, Redo, restoring an earlier operation | `GraphViewModel`, as a `GraphAction`, one at a time |
  | A stale working copy | `GraphViewModel`, with `updateStale` |
  | Fetch, push, the check for remote changes | `SyncModel`. Only the push of the Push window runs in its `PushSheetModel` |
  | The open project, new repositories | `ProjectSession` |
  | jj's config | `ProjectsEnvironment`, which tells the listeners of `configWrites` |
  | The remotes of a repository | `SettingsViewModel`, through `SettingsRepoReads` |

  Only two others change bookmarks and tags: `PushSheetModel` in the Push window, and `HomePageViewModel` for the toast
  after a project opened.

  An action that needs several jj commands must hand them to the runner one after the other, as `ref_delete_flow.dart`
  does. Each writes its own operation, as in the terminal, and one that fails stops the rest.

### AD-14 — jj's settings stay in jj's config

- **Binds:** `app/lib/src/features/settings/`, `packages/zanshin_settings`, every feature that remembers something
- **Prevents:** Two values for one setting, and a CLI that acts differently from Zanshin.
- **Rule:**
  - A setting that jj has must be read and written in jj's config, as `jj config` does, and must be stored nowhere else.
  - What jj does not know belongs in `settings.json`, also what Zanshin remembers for each project. Only a list that
    grows with the project's changes, such as the Viewed marks or the expanded stacks, must go into the project's own
    file in `projects/` beside it.
  - Each project has its last known status and bookmark in `settings.json`, because the Projects window must not open
    every repository.
  - The macOS Runner remembers the position and size of the windows, in the user defaults of macOS.

## Consistency conventions

They are in `project-context.md`, as AR-P-1 to AR-P-9. The [glossary](../glossary.md) names the things, and the
[design system](../../implementation-artifacts/design_system/readme.md) says how they look and speak.

## Stack

The file named here says which versions Zanshin accepts, and `Cargo.lock` or `pubspec.lock` which one it uses. Some
differ: Rust is exactly the version in its file, cbindgen and `flatc` are the installed ones, and Flutter and Dart are
the installed `main`, of which the file gives only the oldest version that works.

| Name | For | Version |
|---|---|---|
| jj-lib, parts of jj-cli | Reading and changing repositories | Root `Cargo.toml` |
| `gix` | Git's own repository and config, where jj-lib has no call for it | Root `Cargo.toml` |
| Rust | The crates | `rust-toolchain.toml` |
| Flutter and Dart from `main` | The app and the packages | `app/pubspec.yaml` |
| FlatBuffers | The wire (AD-3) | Root `Cargo.toml`, `packages/zanshin_core/pubspec.yaml` |
| cbindgen | The C header | None fixed (`docs/development-setup.md`) |
| ffigen | The Dart bindings of the C header | `packages/zanshin_core/pubspec.yaml` |
| `notify-debouncer-full` | The watcher (AD-5) | Root `Cargo.toml` |
| `tracing` | The log | Root `Cargo.toml` |
| inject.dart | The objects of the app (AD-10) | `app/pubspec.yaml` |
| Freezed | The model of the settings (AD-14) | `packages/zanshin_settings/pubspec.yaml` |
| `material_ui` | The app widget, the theme, text fields and selected text | `app/pubspec.yaml` |
| Widgetbook | The catalogue | `app/pubspec.yaml` |

## Structural seed and operations

How a verb runs:

```mermaid
sequenceDiagram
  participant V as View
  participant G as GraphViewModel
  participant W as Worker isolate
  participant R as zanshin-ffi, zanshin-jj
  participant D as Repository on disk
  V->>G: run(GraphAction)
  G->>W: WorkerCommand
  W->>R: C function with the handle
  R->>D: snapshot, transaction, operation
  R-->>W: Envelope
  W-->>G: result, with jj's warnings
  G->>W: read the graph again at once
  D-->>R: the watcher sees the new operation
  R-->>W: event
  W-->>G: OpHeadsChangedEvent
  G->>W: read it again, as after every new operation
```

How to add a verb, step by step, is in `project-context.md`, "Adding a verb".

`cargo make build` makes the app with an ad hoc signature only, without a Developer ID. What waits for the release is in
`project-context.md`, "Scope".

## Contract index

| Contract | Owner | Where |
|---|---|---|
| C functions | `zanshin-ffi` | `crates/zanshin-ffi/include/zanshin_ffi.h`, explained in `docs/ffi-abi.md` |
| What a buffer holds | `zanshin-ffi` | `schemas/envelope.fbs` |
| Error codes and warnings | `zanshin-ffi` | `docs/rust-error-codes.md` |
| Rust API | `zanshin-jj` | `crates/zanshin-jj/src/lib.rs` |
| Dart API | `zanshin_core` | `packages/zanshin_core/lib/zanshin_core.dart` |
| Layout of the graph | `zanshin_core` | `docs/graph-layout.md` |
| Settings file | `zanshin_settings` | `packages/zanshin_settings/lib/src/model/app_settings.dart` |
| Services of macOS | `zanshin_shell` | `packages/zanshin_shell_platform_interface/` |

## Capability map

AD-2, AD-9, AD-10 and AD-12 apply to every area, and AD-4 to every area that reads or changes a repository. What applies
beside them:

| Area | Where in `app/lib/src/` | Decisions |
|---|---|---|
| Graph, search, inspector, diff, jj log Configurations | `features/graph/` | AD-5, AD-11, AD-13, AD-14 |
| Bookmarks and tags | `features/bookmarks/` | AD-5, AD-11, AD-13 |
| Fetch, push, remote changes, Push window | `features/sync/` | AD-5, AD-11, AD-13 |
| Undo Timeline | `features/undo_timeline/` | AD-5, AD-13, AD-14 |
| Projects window, clone, create, convert | `features/projects/` | AD-5, AD-11, AD-13, AD-14 |
| The project window: the objects of the open project and its page | `features/home/` | AD-11, AD-13 |
| Toolbar, rail, panels, toasts | `features/shell/` | AD-14 |
| Notifications | `features/notifications/` | |
| Settings window | `features/settings/` | AD-5, AD-11, AD-13, AD-14 |
| Windows, dialogs, menu bar | `features/window/`, `app/` | AD-11, AD-13, AD-14 |

## Explicitly deferred decisions

| Decision | Who decides | When |
|---|---|---|
| What 1.0 promises to others: C functions, schema, `zanshin-jj` as a crate | Ralph | Before the first release |
| Whether the minimap and the graph's edges may keep `Isolate.run` | The numbers of a benchmark (Ralph, 2026-11-30) | Story 14.14 |
