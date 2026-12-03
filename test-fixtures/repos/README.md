# Test Fixture Repos

Pre-built jj repository snapshots committed as `.tar.zst` archives, and one plain `.tar`. Rust tests
extract them at runtime via `test_helpers::extract_fixture(name)`; Dart tests in `app/test` open the
plain one with `openFixtureRepo(worker, name)` (`app/test/helpers/fixture_repos.dart`), which unpacks
it with the system `tar`. They are **never rebuilt** during a test run.

## Available Fixtures

| Archive | Contents | Compressed size |
|---|---|---|
| `tiny-3-commits.tar.zst` | 3 linear commits, single author, fixed timestamps | < 50 KB |
| `medium-1k-commits.tar.zst` | 1 000 commits: 200 linear → 3 parallel branches (66 each) → merge → 601 linear; ~30 bookmarks | < 5 MB |
| `large-10k-commits.tar.zst` | 10 000 commits: 2 000 linear → 3 parallel branches (660 each) → merge → 6 019 linear; ~45 bookmarks | ~5 MB |
| `real-shapes.tar` | 14 commits (one hidden) over 8 operations, shaped like a real repository (below) | ~240 KB, uncompressed |

### `real-shapes`

A repository whose key, change id and commit id differ the way they do in jj, with the shapes a
real one has:

- `c1` "Initial commit" with the tag `v1`; `c2` "Add parser" with `main@origin`, tracked, so `c2`
  is trunk and immutable; `c3` "Fix parser", a mutable child of `c2`, with the local `main` (one
  ahead of `main@origin`) and the bookmark `v1`, so the tag and the bookmark named `v1` sit on
  different commits.
- `f1` "Start feature" on `c2` with `feature@origin`, not tracked, and no local `feature`; jj's
  default `immutable_heads()` holds untracked remote bookmarks, so `f1` is immutable too.
- Two sides on `c3` that write `src/parser.rs` differently, and their conflicted merge; a clean
  merge of one side with "Write the guide".
- A divergent change on `c3`: "Refactor the parser", then a second visible commit with its change
  id, "Refactor the parser again", which holds the bookmark `refactor`.
- "Draft notes", re-described in a later operation as "Write notes": the first version is hidden
  and a revset naming its commit id still shows it.
- `@`, an empty change on "Write notes", checked out.
- The remote `origin` in the git config, at `https://example.invalid/real-shapes.git`; no test
  reaches it.

`crates/zanshin-jj/tests/it/real_shapes.rs` checks every shape. `test-fixtures/layouts/real-shapes.json`
is its graph layout, recorded by `app/test/features/graph/real_shapes_layout_test.dart` from a real
worker (`ZANSHIN_RECORD_LAYOUTS=1` rewrites it) and read by `recordedFixtureLayout('real-shapes')`.

It is a plain `.tar` because macOS `tar` reads `.tar.zst` only through an external `zstd`.

Two generator runs give byte-identical archives (`xtask`'s
`real_shapes_builds_byte_identical_archives`): the commit and operation timestamps
(`debug.commit-timestamp`, `debug.operation-timestamp`) and the randomness seed are pinned, the
working-copy state records mtime 0 for every file (`recover` after the checkout), and the tar
writer sorts its entries and pins every header (time = the base timestamp, owner 0, no owner
names, mode 0755 for directories and executables, 0644 for other files). The internal git repository's
`core.ignorecase` and `core.precomposeunicode` come from the file system the generator runs on,
so a run on another file system can change those bytes.

> **`large-10k` is opt-in:** it is *not* produced by `--all`. Generate it deliberately with
> `cargo xtask gen-fixture --size large` (drives the `bench_repo_state_large` decision benchmark,
> Story 3.11 / ADR-0002). Whether the archive is committed in-tree is a separate call — the
> generator (`xtask` `build_large`) is the reviewable recipe.

## Regenerating

```sh
cargo xtask gen-fixture --all                  # tiny, medium and real-shapes
cargo xtask gen-fixture --size real-shapes     # real-shapes alone
```

Archives are regenerated in `test-fixtures/repos/` and should be committed after verification.
`--all` rewrites `real-shapes.tar` too. On another file system its bytes can move (see above);
whenever they do, rewrite the recorded layout with `ZANSHIN_RECORD_LAYOUTS=1` and run
`app/test/features/graph/real_shapes_layout_test.dart`.

## Format

The `.tar.zst` archives use **zstd level 19** compression (high ratio, paid once at generation
time, never at test time); `real-shapes.tar` is not compressed. The `tar` layout mirrors the jj workspace root — extracting to any temp directory gives a
valid, relocatable jj workspace with `.jj/` at its root.

## Why committed?

Committed fixtures give deterministic, reviewable diffs and let CI run tests without a `jj`
binary. The `test_helpers::extract_fixture` helper unpacks the archive into a fresh `TempDir`
for each test, ensuring isolation and automatic cleanup.

## Git attributes

`test-fixtures/**/*.tar.zst` and `test-fixtures/**/*.tar` are declared `binary` in
`.gitattributes` so git never attempts text diffs or line-ending conversion on these files.
