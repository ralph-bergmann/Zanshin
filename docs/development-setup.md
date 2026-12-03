# Development Setup

## Prerequisites

### Rust toolchain

Pinned via `rust-toolchain.toml` — `rustup` installs it automatically on first use.

### Flutter / Dart

Zanshin requires the **Flutter `main` channel** (≥ 3.44.0-1.0.pre-573) for multi-window
support. Stable-channel pins are not viable until multi-window lands on stable; revisit then.

```sh
flutter channel main
flutter upgrade
```

The **windowing feature flag is mandatory**, not optional: the app creates every window
from Dart (splash, then the main window) and its runner attaches none, so without the flag
the app builds but comes up with no window at all. The flag is machine-global — it cannot
be set from this repo — and it is compiled into the app, so re-run the build after
enabling it:

```sh
flutter config --enable-windowing
```

### FlatBuffers compiler (`flatc`)

The FlatBuffers compiler generates the Rust and Dart wire-type accessors from
`schemas/*.fbs`.  The compiler, the Rust crate, and the Dart package **must all be on the
same version line** — currently **25.x**:

| Component | Version | Pin |
|-----------|---------|-----|
| `flatc` (compiler, system install) | `25.12.19` | exact |
| `flatbuffers` (Rust crate, `Cargo.toml`) | `=25.12.19` | exact |
| `flat_buffers` (Dart package, `pubspec.yaml`) | `^25.9.23` | caret (25.x) |

Install via Homebrew:

```sh
brew install flatbuffers
flatc --version   # must print 25.12.19
```

> **Note:** The generated accessors (`envelope_generated.rs`,
> `envelope_zanshin.ffi_generated.dart`, …) are **committed** to the repo — the
> build never regenerates them.  To update them after a schema change, run:
>
> ```sh
> cargo make codegen
> ```
>
> and commit both the schema diff and the regenerated accessors in the same PR.
> Moving to a new `flatc` version requires bumping all three pins atomically.

### `cbindgen` and `ffigen`

These are required by `cargo make codegen` to regenerate the C header
(`crates/zanshin-ffi/include/zanshin_ffi.h`) and the Dart FFI bindings
(`app/lib/src/ffi/bindings.dart`).

```sh
cargo install cbindgen
dart pub global activate ffigen
```

### `cargo-make`

```sh
cargo install cargo-make
```

### The `extra_lints` analyzer plugin

The root `analysis_options.yaml` loads two analyzer plugins: `inject_lints` from pub.dev and
`extra_lints` from a local checkout at `/Users/ralph.bergmann/development/projects/privat/lints`
(absolute path). The gate needs that checkout. It runs `dart analyze --plugins`, so it does not ask
to trust the plugins; a plain `dart analyze` or the IDE skips them until you run
`dart analyze --trust-plugins <repo root>` once after their configuration changed.

`cargo make test` records the checkout's `HEAD` and working tree (files git does not ignore). When
either differs from the last green run, or the checkout appears or disappears, it runs every analyze
step.

### `cargo-sweep` (recommended)

The gate's last step (`gate-sweep`) keeps `target/` under `ZANSHIN_TARGET_MAX_SIZE` (default
`30GB`) by removing the least recently built artifacts; Cargo itself never deletes stale ones.
Without the tool the step only prints a hint.

```sh
cargo install cargo-sweep
```

### `cargo-mutants` (optional)

`cargo make mutants` runs mutation tests on `zanshin-jj` on demand; the gate never runs it. Without
the tool the task stops and names the install command. How to run and read it:
[`mutation-testing.md`](mutation-testing.md).

```sh
cargo install --locked cargo-mutants
```

## Build & test

```sh
cargo make build   # Rust workspace (release) + Flutter macOS
cargo make test      # quality gate for what changed since the last green run
cargo make test-full # every quality-gate step
cargo make codegen # regenerate C header, Dart bindings, and FlatBuffers accessors (manual, commit result)
```

`cargo make test` plans its steps with `cargo xtask gate-plan` (rules in
`crates/xtask/src/tasks/gate_plan.rs`). Besides the changed paths it runs every step when rustc,
the Dart SDK or Flutter's framework or engine revision changed, every analyze step when the
`extra_lints` checkout changed, and `test-cargo-deny` when that step last ran more than 7 days
ago, since new advisories need no change here. A change to the Swift in
`packages/zanshin_shell_macos/macos/` also runs the runner's XCTests (`test-runner`).
