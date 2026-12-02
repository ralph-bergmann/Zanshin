---
title: 'Settings — what a page writes is what jj reads'
type: bugfix
ticket: '20'
created: '2026-12-02'
status: done
baseline_revision: 'cfa15d9c86844a17ff1c3e66209404c1ab95c63c'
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
  - '{project-root}/_bmad-output/implementation-artifacts/design_system/components/settings/ImmutablePage.prompt.md'
  - '{project-root}/_bmad-output/implementation-artifacts/design_system/components/settings/immutable-page.card.html'
  - '{project-root}/_bmad-output/implementation-artifacts/design_system/components/settings/ConfigFilePage.prompt.md'
  - '{project-root}/_bmad-output/implementation-artifacts/design_system/components/settings/RemotesGroup.prompt.md'
warnings: [oversized]
deferred:
  - summary: >-
      DS publish: the repo files are updated, but the DS artifact and the canvas are not published.
    evidence: |-
      The Chip warning, ImmutablePage, card and readme Sync line changed in the repo; publishing (design-artifacts A + B) needs an approved publish, not run unattended.
    location: >-
      _bmad-output/implementation-artifacts/design_system/
    severity: low
    resolved: >-
      2026-12-02 — done: published to the DS artifact (version 67) and the design canvas, with 14.3 and 14.18.
  - summary: >-
      Running app (Marionette) check not run: chip c++20 on Immutable commits, then open the graph.
    evidence: |-
      Not run unattended; it would write the app registry and a repo config outside the test pins. Manual check: the chip writes present("c++20") and the graph opens without a revset error.
    location: >-
      app/lib/src/features/settings/settings_immutable_page.dart
    severity: low
    resolved: >-
      2026-12-02 — done (Claude, Computer Use): the chip writes present("c++20"), `jj config get` reads it back, the
      alias resolves to main and the graph opens without a revset error.
  - summary: >-
      The DS demo ImmutablePage.jsx still composes chips by the old rule (zsImmSym, bare names) and its zsTomlStr keeps the old quoting.
    evidence: |-
      ImmutablePage.prompt.md and the readme Sync line now say a chip is written present(<name>) quoted as jj quotes a revset symbol, but the JSX demo writes c++20 bare; the card's Result line can show other bytes than the app sends, and its warning sentence spells present(c++20) where the app says present("c++20"). Pre-existing demo logic, to fix with the DS publish.
    location: >-
      _bmad-output/implementation-artifacts/design_system/components/settings/ImmutablePage.jsx
    severity: low
    resolved: >-
      2026-12-02 — fixed (plan-14-20-closing-run, commit dfff46b7): the demo quotes chips as jj does, takes the
      custom revset as typed and writes TOML strings as the app does.
  - summary: >-
      A splash window that openSplash creates and then fails to configure may never be dismissed (unverified).
    evidence: |-
      SplashWindowController.create can throw at the configure method call after the window controller exists; _splashUp then stays false and no dismiss runs. Settle by reading splash_window_controller.dart create() and the runner's WindowingBootstrap configure path to see whether a window is on screen when configure fails.
    location: >-
      app/lib/src/app/boot/zanshin_boot_sequence.dart (_openSplash)
    severity: medium (unverified)
    resolved: >-
      2026-12-02 — rejected (plan-14-20-closing-run): the engine creates the dialog window hidden and shows it only
      on its first frame; a failed configure never presents it, so nothing is on screen to dismiss.
---

<intent-contract>

## Intent

**Problem:** Settings writes text jj reads differently: bookmark chips and the trunk choice quote revset symbols by a rule wider than jj's (`present(c++20)` is a parse error), and string values go raw to `jj config set`, which takes `Jane Doe [C]` as a TOML array and strips the quotes of `"my trunk"` (D24, D25). The Config file, Remotes and Immutable pages, the author fact and the boot splash have smaller faults (D26–D34, T5, report §11.7), and the Settings stand-ins have rules of their own that hid these (T6, T7, T14).

**Approach:** Quote symbols with jj's `format_symbol` rule (`jjRevsetSymbol`), send every string-typed key as a TOML string (a fixed `tomlString`), reproduce each smaller finding in a test first and fix the ones that reproduce, and give the stand-ins jj's rules. One test drives the Settings view model through a real worker.

## Boundaries & Constraints

**Always:**
- Witness rule: every behaviour change has a test seen red without the change, at the level of the defect (widget tests tap/type and read the control; what jj stores, parses or refuses is shown on a real worker, with values that differ from jj's defaults). Record each under `## Verification` → "Witnesses" with the failure line seen.
- Reproduce each finding first. One that does not reproduce gets no fix; record it in `## Auto Run Result` with the reason.
- Keys and scopes written stay as they are. `git.fetch`, `git.push` and the integer keys are still sent raw.
- The Immutable page's Result line shows exactly the bytes sent (`tomlString(alias)`).
- New user-visible text goes into `app/lib/l10n/app_en.arb` with a description; regenerate the localizations.
- Comments name no stories, epics or finding ids.

**Never:**
- No copy of jj's TOML value rule in Dart: the config stand-in records the bytes it was sent and does not turn them into a stored value.
- Do not move the quoting rule to one home (14.13 item 5); reuse `jjRevsetSymbol` from `graph_layout.dart` as the Settings code already reuses `jjRefSymbol`.
- No source hint for workspace/env overrides; no "jj's default" entry in the trunk select (report §10.7).
- No full gate (`cargo make test`, `test-full`, `coverage`): targeted checks only (see Verification).
- Do not rewrite tests 14.22 owns beyond what this change breaks.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|---|---|---|---|
| Chip names | `ImmutableHeads(bookmarks: ['c++20','foo-','a@b','main'])` | `present("c++20") \| present("foo-") \| present("a@b") \| present(main)` (built-ins first as today) | — |
| Trunk choice | remote bookmark `c++20` on `origin`; `main` on `my-remote.x` | `"c++20"@origin`; `main@my-remote.x` (each part by `jjRevsetSymbol`) | — |
| Parse chip | `present(main)`, `present("c++20")` | chips `main`, `c++20` | — |
| Parse custom | `present("main"@"origin")`, `present(main@origin)`, `present(c++20)`, `present( "x"  )` non-canonical | stays custom; compose(parse(a)) == a for page-written aliases | — |
| String value | Name `Jane Doe [C]`; Trunk › Custom `"my trunk"`; Name `a\b` | sent `"Jane Doe [C]"`, `'"my trunk"'`, `'a\b'`; read back unchanged | jj refusal → row error as today |
| tomlString | text with `'` and `"` and `\`; newline/tab | escaped basic string, valid TOML; `tomlStringValue(tomlString(t)) == t` | — |
| Trunk › Custom empty | value only in user scope | no `unset --repo` (or, if reproduced otherwise, the actual fault fixed) | — |
| Config stand-in unset | key the scope's file does not hold | throws `ZanshinFfiException('jj.config_not_found', '"<name>" doesn\'t exist')` | — |
| Splash fails | `openSplash` throws | main window still opens; failure logged; no dismiss of a splash never shown | log SEVERE |
| Main fails | splash shown, `openMain` throws | splash dismissed; failure logged | log SEVERE |

</intent-contract>

## Code Map

- `app/lib/src/features/settings/immutable_heads.dart` -- `compose` (l.96-106) uses `_bareSymbol` (l.218, too wide); `_bookmarkOf` (l.64-73) makes chips; `tomlString` (l.205-209) emits invalid TOML for a backslash; `tomlStringValue` reads TOML strings. Remove `_bareSymbol`/`_quoted` once unused.
- `app/lib/src/features/graph/graph_layout.dart:236-251` -- `jjRevsetSymbol` (jj's `format_symbol`, `dsl/src/revset_parser.rs:727-740` @ v0.47.1) to reuse; `revsetStringLiteral` is in `packages/zanshin_core/lib/src/revset_text.dart`.
- `app/lib/src/features/settings/settings_view_model.dart` -- `setConfig` l.289 (raw), `unsetConfig` l.306, `writeImmutable` l.327, `revsetError` l.274, `runRemote` l.349-388, trunk choices l.619 (`'$name@$remote'`), `builtinMatches['tags()']` (local tag names, `_readBuiltinMatches` l.598-609), `SettingsRepoReads` l.718-751, `RepoSettingsReads` l.757-822.
- String-key callers of `setConfig`: `settings_general_tab.dart:466` (Identity name/email, user), `settings_project_tab.dart:217` (Trunk › Custom), `:256-260` and `:277` (project email), `:443` (trunk select), `settings_view_model.dart:333` (immutable alias). Raw stays: `settings_project_tab.dart:398` (git.fetch/git.push), `settings_general_tab.dart:624` (integers).
- `app/lib/src/features/settings/settings_immutable_page.dart` -- `_BookmarksRow` l.182-238 builds `ZsChip(kind: filter, onRemove: …, identifier: 'settings-immutable-chip-$name')`; Custom field validate l.172 checks `text.trim()` alone (T5); Result line l.313-326.
- `packages/zanshin_ui/lib/src/controls/zs_chip.dart` -- `ZsChip` (no slot before the ✕ today; `_RemoveButton` l.364-407; chip semantics label = label, l.117-121).
- `app/lib/src/features/settings/settings_config_file_page.dart` -- `show()` l.346-354 only sets selection (programmatic change never reveals the caret); `_diskChanged` l.412-441 returns early at l.423 when the disk equals `_saved`, leaving a stale `disk`; `reload()` l.293-299 adopts `disk`.
- `app/lib/src/features/settings/settings_group.dart:47-56` -- first child bare, later ones in an unkeyed `DecoratedBox`; children's keys never reach the Column (D27). Callers: only the remotes group passes keyed children.
- `app/lib/src/features/settings/settings_remotes_group.dart` -- `_RemotesController.form` l.91 (`({_Mode mode, String? of})?`), `open` l.103, `close` l.110-117, `_Rows.build` l.152-197 (empty text only when `form == null`, l.161), `_FormController.run` l.544-568 (returns before `onDone` when the form unmounted mid-run → `form` stays; D28), `_RemoteLabel` l.241-276 (label `settingsRemoteRow(name, url)`, push line inside `ExcludeSemantics`; D30). ARB `settingsRemoteRow` at `app/lib/l10n/app_en.arb:2337`.
- `app/lib/src/features/settings/settings_author_fact.dart:24-27` -- returns `SizedBox.shrink()` when `vm.workingCopyAuthor == null`, yet sits in `Column(spacing: 18)` in `settings_project_tab.dart:116-142` and `settings_general_tab.dart:85-110`.
- `app/lib/src/app/boot/zanshin_boot_sequence.dart` -- `splashIndicatorMinShow` l.18-21 (3 s, comment about the card being worked on); `_showSplash` l.115-122 stores `_splashOpening` unawaited; `_openMain` l.163-193 awaits it (a splash failure stops the main window), and skips `dismissSplash` when `openMain` throws. Real host `zanshin_window_host.dart` (both calls can throw: method channel `PlatformException`, `AppWindows.create` `StateError`).
- Tests: `app/test/features/settings/immutable_heads_test.dart` (l.25-32 compose, T4), `settings_window_test.dart` (raw-text pins l.273, :309, :793, :806, :897, :928, :954 — T3; T5 tests l.933-942, l.959-970 key `rig.reads.errors['bad((']`; read-back-after-write tests l.256-283, l.657-700, l.797-813, l.888-909, l.991-1032), `settings_config_file_page_test.dart` (copy l.296-330 for D26, l.453-478 for D29), `settings_remotes_group_test.dart` (helpers l.443-507; copy l.138-189 outside change, l.271-294 rename, l.88 semantics label), `repo_settings_reads_test.dart` (real worker: `ZanshinWorker.start()`, temp dir, `initRepo`, `WorkerProjectRepos(worker).open`), `app/test/app/boot/zanshin_boot_sequence_test.dart` (`FakeBootWindowHost` l.33-80, copy l.354-384), `app/test/features/graph/graph_actions_test.dart:243` (reads back after a write through the same fake).
- Stand-ins: `app/test/helpers/fake_projects_environment.dart` (`configSet` l.142-161 quotes by its own rule and stores; `configUnset` l.164-172 never fails; neither records `workspaceRoot`), `app/test/helpers/fake_settings_reads.dart` (`revsetCounts` l.100-109 answers every unscripted revset as valid; `localBookmarks` l.97 `['develop','main']`, `remoteBookmarks` l.94 `['main','dev']`; every answer in microtasks; only `verbGate` holds), `app/test/helpers/settings_rig.dart` (`calls` = `env.configCalls`).
- Real environment: `DesktopProjectsEnvironment(worker, diagnostics: …)` in `app/lib/src/features/projects/projects_environment.dart:164-270`; stub diagnostics as in `app/test/features/projects/projects_environment_test.dart:211-212`. In `flutter test` the env pins `JJ_CONFIG=""` (no user-scope file: user-scope writes fail with `jj.config_path_not_found`), `XDG_CONFIG_HOME=target/test-xdg-config` (repo scope works), `JJ_USER`/`JJ_EMAIL` (read `user.name` back from the repo-source entry of `configList`, which includes overridden entries).
- Error code for a missing key on unset: `jj.config_not_found`, context `"<name>" doesn't exist` (`crates/zanshin-ffi/src/config.rs:264`, `crates/zanshin-jj/src/config_cmd.rs:1066`).

## Tasks & Acceptance

**Execution:**
- [x] `app/lib/src/features/settings/immutable_heads.dart` -- `compose` writes each chip as `present(${jjRevsetSymbol(name)})`; `_bookmarkOf` makes a chip only when the term is `present(<inner>)` with `inner` one identifier or one revset string literal (`"…"`, escapes `\" \\ \t \r \n \0 \e \xHH`) whose name gives back exactly `inner` through `jjRevsetSymbol` (so parse→compose round-trips), and a bare term only when it is a known bookmark and `jjRevsetSymbol(term) == term`; fix `tomlString` (backslash, control characters) keeping the DS order (double quotes; single quotes when it holds `"`; escaped basic string otherwise) -- D24, D32, report §11.7 backslash.
- [x] `app/lib/src/features/settings/settings_view_model.dart` -- add `setString(scope, name, text)` = `setConfig(scope, name, tomlString(text))`; `writeImmutable` uses it; trunk choices built by a top-level `trunkChoice(name, remote)` = `'${jjRevsetSymbol(name)}@${jjRevsetSymbol(remote)}'` -- D24, D25.
- [x] `settings_general_tab.dart`, `settings_project_tab.dart` -- string-key callers use `setString`; git.fetch/git.push and integers stay raw. Trunk › Custom with an empty field: reproduce §11.7 first (value only in user scope); fix what reproduces (expected: do not run `unset --repo` when the repo file holds no trunk) -- D25, §11.7.
- [x] `settings_immutable_page.dart` -- Custom field validates `heads.copyWith(custom: text.trim()).compose()` (T5); a chip whose name is in `vm.builtinMatches['tags()']` shows the `tag` glyph in `--warn` before its ✕ with tooltip and VoiceOver text "A tag is named ‹name› too. jj reads present(‹name›) as the tag." (new ARB string) -- D31 / decision 14.j.
- [x] `packages/zanshin_ui/lib/src/controls/zs_chip.dart` -- the smallest addition that lets a chip show a warning glyph with a tooltip before its ✕ and adds the sentence to the chip's semantics; widget test in `packages/zanshin_ui/test` -- item 3.
- [x] `settings_config_file_page.dart` -- `show()` brings the marked offset into view after the frame (e.g. `EditableTextState.bringIntoView` via the focus node's context); `_diskChanged` clears `disk` (and notifies) when the file equals `_saved` -- D26, D29.
- [x] `settings_group.dart` -- every child in the same wrapper type, carrying the child's key (`ValueKey<Key>(child.key)`), so a keyed form keeps its element -- D27.
- [x] `settings_remotes_group.dart` -- the controller closes `form` when the view model's `remoteList` no longer holds `form.of` (listener on the vm, removed on dispose); push URL joins the row's semantics label when it differs (new ARB string, e.g. `settingsRemoteRowPush`) -- D28, D30.
- [x] `settings_project_tab.dart`, `settings_general_tab.dart` (or `settings_author_fact.dart`) -- the author fact is not a Column child while it shows nothing -- D33.
- [x] `zanshin_boot_sequence.dart` -- `splashIndicatorMinShow` = 1 s, comment without the sentence about the card; a failed `openSplash` is logged and the main window still opens (no dismiss of a splash that never opened, no unhandled async error); a failed `openMain`/`openProjects` still dismisses a shown splash -- D34, decision 14.m.
- [x] `app/test/helpers/fake_projects_environment.dart` -- `configSet` records the exact bytes (`set <scope> <name> <value>`, unchanged format) plus the `workspaceRoot` of each write (a new list, so existing expectations keep their format) and stores nothing; a test that needs the page to show a value after a write scripts jj's answer itself (e.g. an `onConfigSet` hook that sets `configEntries`); `configUnset` throws `jj.config_not_found` for a key the scope does not hold, else removes it -- T6.
- [x] `app/test/helpers/fake_settings_reads.dart` -- `revsetCounts` refuses (`jj.revset_resolution_error`) an expression the test did not register (keep the page's own count expression registered by default); `localBookmarks`/`remoteBookmarks` include a name that needs quotes (e.g. `c++20`); a way to hold an answer (e.g. `Completer? countGate` in `revsetCounts`) so a test sees the page between the remote verb and its re-read -- T7, T14.
- [x] Tests -- update T3 pins to the TOML bytes, T4 to names the two rules quote differently, T5 keys to the composed alias; fix the read-back tests the stand-in change breaks by scripting jj's answer; add the witnesses below.
- [x] `app/test/features/settings/settings_real_worker_test.dart` (new) -- real worker on a temp repo: through `SettingsViewModel` with `DesktopProjectsEnvironment` and `WorkerProjectRepos` (fallback: the environment with the same bytes the page sends, if the view model cannot run outside a widget test — record why), write at repo scope `user.name` `Jane Doe [C]`, `"my trunk"` and `a\b`, read each back unchanged from the repo-source `configList` entry; write the immutable alias with chips `c++20`, `foo-`, `a@b` and a trunk `trunkChoice('c++20','origin')`, and show jj parses both (`revsetCounts` of `::immutable_heads()` and `present(trunk())` without error; red with the old rule) -- C2, criteria 1, 2, 9.
- [x] `_bmad-output/implementation-artifacts/design_system/components/settings/immutable-page.card.html`, `ImmutablePage.prompt.md` -- show the tag-warning chip, through the `design-artifacts` skill; if its publish step cannot run unattended, update the repo files and record the publish under `deferred:`.
- [ ] Running app (Marionette): add the bookmark `c++20` on Immutable commits, then open the graph; if the app cannot be run unattended, record it under `deferred:`.

**Acceptance Criteria:**
- Given chips or a trunk choice whose name is not a jj identifier, when the page writes the alias, then each name (and each part of `name@remote`) is quoted and jj parses the alias on a real worker; an identifier stays bare.
- Given Identity › Name `Jane Doe [C]` or Trunk › Custom `"my trunk"`, when saved, then the recorded bytes are the TOML string the Result line would show, and a real worker reads the text back unchanged, quotes included.
- Given a chip whose name a tag also has, when the page shows, then the chip still writes `present(<name>)` and shows the warn `tag` glyph before its ✕ with the tooltip, and VoiceOver reads the sentence.
- Given an alias with `present("main"@"origin")`, when the page reads it, then it stays custom, and an alias the page wrote parses and composes back to the same text.
- Given a marked line out of view, when Show is tapped or a save is refused, then the line is on screen; given an edit, when the disk changes to X and back, then the notice is gone and the page keeps the draft and the saved text.
- Given an open remote form, when the list above changes it keeps its text; when its remote is gone or the rename landed, it closes, the empty-list text shows, and a remote with the old name does not reopen it; VoiceOver reads a differing push URL.
- Given no author fact, the tabs lay out without its gap; a failing splash or main-window call is logged and leaves neither no window nor a hanging splash; the splash stays at least 1 s once shown.

## Implementation Notes

- `ZsChip.warning` puts the sentence in the chip's semantics `hint` and a `ZsTooltip` on the glyph; the hint is set for every kind (a ternary on the kind pushed `build` over the cognitive-complexity limit), documented as filter-only.
- The ARB string takes the name and its revset spelling: "A tag is named {name} too. jj reads present({symbol}) as the tag." (`symbol` = `jjRevsetSymbol(name)`).
- Trunk › Custom empty: an empty field unsets only when the repo file holds a trunk (`hasRepoValue`), else it writes nothing.
- The splash: `_openSplash` catches and logs; `_splashUp` gates the dismiss; a failed app window still dismisses a splash that came up. The main window still waits out the minimum after a failed splash (the timer runs either way).
- The real-worker test writes the immutable alias without the built-ins: `builtin_immutable_heads()` holds `trunk()` bare, and with no remote bookmark `c++20@origin` the count fails with "Revision doesn't exist" (a resolution error, not a parse error). `present(trunk())` resolves.
- The real-worker test waits for the view model's first project read before writing: that read lands later than a write's re-read otherwise and overwrites it (the view model's load is not ordered against writes; outside this change).
- DS (decision 14.j): `Chip` gains `warning` (`.zs-chip-warn`, `Chip.jsx/.d.ts/.prompt.md`, `controls.css`), `ImmutablePage` passes it; `_ds_bundle.js` blocks by hand; card shows `v1.4.2` as a bookmark and a tag; checked in the `design-system-preview` server (glyph in `--warn`, before the ✕, description set).

## Plan Change Log

## Review Triage Log

### 2026-12-02 — Review pass
- verdicts: 44 findings — high 0, medium 0, low 32, false 11, maybe-false 1
- findings:
  - `[low]` `[patch]` verification-gap: the Project tab Email field's `setString` is unpinned — added a submit of `a\b` into `settings-project-email` to the identity-switch test; red with `setConfig` (`Actual: 'set repo user.email a\\b'`).
  - `[low]` `[patch]` verification-gap: Trunk › Custom's `unset --repo` arm (repo holds a trunk) is untested — new test seeds a repo trunk and pins `unset repo revset-aliases."trunk()"`; red with the arm dropped.
  - `[low]` `[patch]` verification-gap: the `opened &&` guard on `onShown` is unpinned — the main-window-fails test passes an `onShown`; red with the guard dropped.
  - `[low]` `[reject]` intent-alignment: §11.7's refusal and T5 are shown against stand-ins, not a real worker — jj's `unset` refusal of a missing key is covered by `crates/zanshin-jj/src/config_cmd.rs` tests (`"nope" doesn't exist`); T5 is page validation; the stand-in now follows jj's rule.
  - `[low]` `[reject]` intent-alignment: criterion 9 drives the view model, not a page widget — the pages call exactly `setString`/`writeImmutable`; widget tests pin the bytes they pass; a real worker inside a widget test needs `runAsync` plumbing the gain does not justify.
  - `[low]` `[reject]` intent-alignment: the real-worker test reads back through `configList` + `tomlStringValue`, not `jj config get` — `JJ_USER` (test pin) overrides `user.name` for `get`; `configList` returns jj's own repr, so a wrong store would show.
  - `[low]` `[reject]` intent-alignment: "the alias resolves" is shown as a parse, not a resolution — the defect (D24) is a parse error; resolving `"c++20"@origin` needs a fetched remote fixture.
  - `[low]` `[reject]` intent-alignment: the Result line matching the sent bytes is true by construction, untested — both use `tomlString(compose())`; a test would compare one function with itself.
  - `[false]` `[reject]` intent-alignment: criterion 4 implemented as "canonical spelling only" — "only when" is a necessary condition and the round-trip clause requires it; not a defect.
  - `[false]` `[reject]` intent-alignment: D29's "Reload, expect the saved text" not exercised — the notice (and its Reload) goes once the file equals the saved text, as the criterion's second half asks; the test checks the draft and Revert.
  - `[low]` `[reject]` intent-alignment: a failed splash still delays the main window by the 1 s minimum — a splash failure is rare and the delay is bounded by 1 s; a fix adds a branch to the gate (same as blind B6).
  - `[false]` `[reject]` intent-alignment: the tag sentence spells `present("c++20")` where the ticket writes `present(‹name›)` — the quoted spelling is what jj reads; for identifiers they are equal. DS publish is already deferred.
  - `[low]` `[reject]` intent-alignment: T4's cited tests are unchanged; sibling tests with differing names were added — equivalent coverage of the same compose and trunk paths.
  - `[low]` `[patch]` intent-alignment: `configCallRoots` recorded but never read — the Trunk › Custom test now pins the root to the project (shares the blind-hunter finding).
  - `[low]` `[defer]` intent-alignment: Marionette run not done — already in `deferred:`.
  - `[false]` `[reject]` intent-alignment: every string write now sends different bytes (boundary) — the 2026-12-01 decision defines "the typed value, sent as a TOML string"; stored values that were right stay right.
  - `[false]` `[reject]` intent-alignment (divergence on `onShown` change) — skipping `onShown` when no window opened is the guard VG3 pins; nothing post-launch should run without a window.
  - `[low]` `[defer]` blind: DS `ImmutablePage.jsx` still composes chips by the old rule and old `zsTomlStr` — pre-existing demo logic; deferred with the DS publish.
  - `[low]` `[defer]` blind: DS warning sentence spells the name raw — same root as the row above; deferred.
  - `[false]` `[reject]` blind: aliases written by the old page "silently change meaning" — jj always read `present(foo-)` as parents of `foo`; the page now shows the term as custom, which is what jj reads; nothing is rewritten.
  - `[low]` `[reject]` blind: an auto-closed remote form drops keyboard focus — the successful-rename path already closed through `onDone` → `close()` without refocus; the remote's ••• no longer exists to refocus; adding a focus target is new design.
  - `[false]` `[reject]` blind: a failed main window leaves the app with no window — the intent asks that it not leave the splash up, which holds; no window can be opened when the host refuses (the plan AC wording overreached).
  - `[low]` `[reject]` blind: a failed splash delays the main window — rare, bounded at 1 s; fix adds a branch.
  - `[low]` `[reject]` blind: the 1-second test checks only the constant — the existing timing tests pump `splashIndicatorMinShow`, so they exercise the held time with the new value.
  - `[low]` `[reject]` blind: the outer catch logs "Closing the splash window failed" for any error — only `dismissSplash` can throw there in practice (`_splashOpening` never fails, `onShown` runs unawaited).
  - `[low]` `[reject]` blind: the tag warning goes stale until reload — `builtinMatches` was already read only on load for the Tags switch hint; tagging in a terminal while Settings is open is rare; a fix adds a re-read path.
  - `[low]` `[patch]` blind: `configCallRoots` unasserted — fixed with the intent-alignment row above.
  - `[low]` `[reject]` blind: Trunk › Custom: empty with a user-only trunk gives no sign; validate untrimmed — the user trunk still applies and the field shows it again; jj's parser ignores the surrounding whitespace, so validation is equal.
  - `[low]` `[reject]` blind: `ZsChip.hint` set for every kind — no caller passes a warning to a non-filter chip; the kind ternary breaks the cognitive-complexity lint (Implementation Notes).
  - `[low]` `[patch]` blind: `tomlString` doc omits two conditions — doc comment now states all three cases.
  - `[false]` `[reject]` blind: the plan has no review record — this entry is it; the log is written at triage.
  - `[low]` `[reject]` blind: `settingsRemoteRowPush` hard-codes "push" — one locale; cosmetic.
  - `[low]` `[reject]` edge: `dismissSplash` throwing skips `onShown` — pre-existing (the old code skipped it the same way); a fix adds a guard.
  - `[maybe-false]` `[defer]` edge: `openSplash` failing after the native window exists leaves a splash undismissed — settle by reading `SplashWindowController.create` and the runner's configure path; medium if true.
  - `[false]` `[reject]` edge: the `vm` setter does not recheck the form — no caller swaps the view model (`SettingsRemotesGroup` is built once through the inject graph).
  - `[low]` `[reject]` edge: the tag warning goes stale after a terminal tag change — same as the blind row.
  - `[low]` `[reject]` edge: a trunk set only in the workspace layer is not removed by an empty field — workspace-layer revset aliases are rare; before, jj refused the repo unset with an error.
  - `[low]` `[reject]` edge: `ZsChip` hint on non-filter kinds — same as the blind row.
  - `[low]` `[reject]` edge: an old-spelling trunk `c++20@origin` is listed beside `"c++20"@origin` — the extra option is the stored value, shown so the user sees what is stored; it is invalid in jj either way.
  - `[low]` `[reject]` edge: re-reading a page-written alias whose custom holds `present(x)` with others on reorders terms — union order does not change what jj reads; `writeImmutable` only writes on a user change.
  - `[false]` `[reject]` edge: the push URL joins the label even when equal to the fetch URL — `pushUrl` is null unless a separate push URL is set, the same condition that shows the visible push line.
  - `[low]` `[reject]` edge: the min-show timer starts before `openSplash` completes — pre-existing; the open takes milliseconds.
  - `[false]` `[reject]` edge: `git.fetch`/`git.push` stay raw — the intent says they are sent as today.

## Design Notes

- Chip parse round-trip: canonical-only chips keep "read and write back unchanged gives the same text". Example: `present("c++20")` → chip → `present("c++20")`; `present('c++20')` and `present( main )` stay custom (they are valid jj, just not the page's spelling).
- `tomlString`: plain `"t"` when `t` has no `"`, `\` or control character; else `'t'` when it has no `'` and no control character but tab; else a basic string with `\\ \" \b \t \n \f \r` and `\uXXXX` for other controls. Unit-test `tomlStringValue(tomlString(t)) == t` over these cases.
- Config stand-in: recording only. Example in a test that needs the row to show the written value:
  `rig.env.onConfigSet = (scope, name, value) => rig.env.configEntries[name] = [ConfigEntry(name: name, value: '10', source: ConfigValueSource.user, …)];` — the test, not the fake, says what jj lists.
- D28 race witness: hold `revsetCounts` (which `recountImmutable` calls after the re-read in `runRemote`), settle so the page rebuilds with the renamed list, release, then expect no `settings-remote-form`; add a remote with the old name and expect still no form.

## Verification

**Commands:**
- `cargo make test-app test/features/settings test/app/boot test/features/graph/graph_actions_test.dart test/features/projects` (the gate's pinned env: `JJ_CONFIG=""`, `XDG_CONFIG_HOME=target/test-xdg-config`; build the cdylib first if stale) -- expected: all pass.
- `cargo make --allow-private test-ui` -- expected: pass.
- `cargo make --allow-private test-dart-analyze` (app) and `test-ui-analyze` -- expected: no findings.
- `dart format --set-exit-if-changed app packages/zanshin_ui` -- expected: no changes.

**Witnesses:** (each run with the lib change taken back, the tests and stand-ins kept)

- `immutable_heads_test` "compose quotes a chip that is no revset identifier…" — `Actual: '… | present(c++20) | present(foo-) | present(a@b) | …'`.
- `immutable_heads_test` "parse: a chip only in the page's own spelling…" — `Expected: <Instance of 'ImmutableHeads'>` (a non-canonical term became a chip).
- `immutable_heads_test` "tomlString: a backslash or a tab is a literal string…" — `Expected: '\'a\\b\'' Actual: '"a\\b"'`; "tomlStringValue reads back what tomlString writes" — `Expected: 'a\\b' Actual: 'a\b'`.
- `settings_window_test` Name/Email/Trunk/identity/immutable pins (T3) — e.g. `Actual: ['set user user.name Jane Doe [C]', 'set user user.email a\\b']`, `Actual: ['set repo revset-aliases."trunk()" main@origin']`.
- `settings_window_test` "a Trunk pick of a name that is no identifier quotes it…" — no option `"c++20"@origin` (the old choice read `c++20@origin`).
- `settings_window_test` "a chip whose name is no identifier is written quoted…" — `Which: at location [0] is 'set repo revset-aliases."immutable_heads()" builtin_immutable_heads() …'`.
- `settings_window_test` "Trunk › Custom … empty with only a user trunk removes nothing" (§11.7, reproduced: jj refuses `unset --repo` with `jj.config_not_found`) — `Expected: empty Actual: ['unset repo revset-aliases."trunk()"']`.
- `settings_window_test` "a custom revset jj cannot resolve within the alias…" (T5) — `Found 0 widgets with text "Failed to parse revset"`; "a pending valid custom revset is written…" — `Actual: []`.
- `settings_window_test` "a chip a tag shares its name with warns…" (D31) — `Expected: ['tag', 'close'] Actual: ['close']`.
- `settings_window_test` "without an author fact Identity and View state stand one gap apart" (D33) — `Expected: <18> Actual: <36.0>`; "…the General tab ends with Identity" — `Expected: <1588.0> Actual: <1606.0>`.
- `settings_config_file_page_test` "a refused Save and Show bring a marked spot…" (D26) — `Expected: true Actual: <false>` (the refused Save); "a change on disk and back to the saved text drops the notice…" (D29) — the notice still found.
- `settings_remotes_group_test` "an open form keeps its text when the remote above it goes" (D27) — `Actual: 'jj git remote set-url upstream'` (the push field lost); "a landed rename closes its form…" (D28) — `settings-remote-form` found after `upstream` came back; "a form whose remote another window removes closes…" — no empty-list text; the list test (D30) — no semantics label `upstream, …, push git@github.com:ralph/x.git`.
- `zanshin_boot_sequence_test` "a splash window that cannot open…" (D34) — uncaught `StateError` and `Actual: ['splash']`; "a main window that cannot open still dismisses…" — `Actual: ['splash', 'main']`; "…stays at least one second" — `Actual: Duration:<0:00:03.000000>`.
- `settings_real_worker_test` (C2) with `setString` raw, `trunkChoice` unquoted and the old chip rule — "a string value…" `Expected: true Actual: <false>` for `Jane Doe [C]`; "chips and a trunk…" `Actual: 'Invalid \`revset-aliases.immutable_heads()\`:  --> 1:12 …'`.
- `settings_window_test` "the identity switch sets and unsets the repo email" (the Project Email field, onCommit back on `setConfig`) — `Expected: 'set repo user.email \'a\\b\'' Actual: 'set repo user.email a\\b'`.
- `settings_window_test` "Trunk › Custom empty with the repo's own trunk unsets it at repo scope" (the `unset --repo` arm dropped) — `Expected: ['unset repo revset-aliases."trunk()"'] Actual: []`. The Trunk › Custom write's root is pinned to the project (`configCallRoots`).
- `zanshin_boot_sequence_test` "a main window that cannot open still dismisses the splash…; onShown does not run" (the `opened &&` guard dropped) — `Actual: ['splash', 'main', 'dismiss', 'shown']`.
- `packages/zanshin_ui` `zs_chip_test` "a filter chip with a warning…" — does not compile without `ZsChip.warning`.

**Ran (all green):** `cargo make test-app test/features/settings test/app/boot test/features/graph/graph_actions_test.dart test/features/projects test/features/home test/l10n test/architecture test/features/graph/graph_real_repo_test.dart` (573 tests); `cargo make --allow-private test-ui` (530); `test-dart-analyze` and `test-ui-analyze` (0 findings); `dart format --set-exit-if-changed app packages/zanshin_ui` (0 changed).

**Manual checks:**
- Running app: chip `c++20` on Immutable commits writes `present("c++20")` and the graph opens without a revset error (or recorded under `deferred:`).

## Auto Run Result

Status: built

**Summary.** Settings now writes what jj reads. Bookmark chips and trunk choices quote revset symbols by jj's `format_symbol` rule (`present("c++20")`, `"c++20"@origin`); every string-typed key goes to `jj config set` as a TOML string through `SettingsViewModel.setString` (a fixed `tomlString`, backslash and control characters included), while `git.fetch`, `git.push` and the integer keys stay raw. Every finding reproduced (D24–D34, T5, report §11.7) and is fixed; none was dropped as not reproducing. §11.7 reproduced in a different shape: jj refuses `unset --repo` for a trunk only the user scope holds, so the field now unsets only when the repo file holds a trunk.

**Files changed.**
- `app/lib/src/features/settings/immutable_heads.dart` — chips by `jjRevsetSymbol`; canonical-only chip parse; `tomlString` fixed.
- `app/lib/src/features/settings/settings_view_model.dart` — `setString`, `trunkChoice`.
- `app/lib/src/features/settings/settings_general_tab.dart`, `settings_project_tab.dart` — string keys through `setString`; Trunk › Custom empty only unsets a repo trunk; author fact not a child while empty.
- `app/lib/src/features/settings/settings_immutable_page.dart` — Custom field validates the whole alias; tag warning on a chip.
- `app/lib/src/features/settings/settings_config_file_page.dart` — Show / refused save scroll the mark into view; the disk notice clears when the file is back to the saved text.
- `app/lib/src/features/settings/settings_group.dart` — one keyed wrapper per row.
- `app/lib/src/features/settings/settings_remotes_group.dart` — a form closes when its remote leaves the list; push URL in the VoiceOver label.
- `app/lib/src/app/boot/zanshin_boot_sequence.dart` — 1 s minimum; a failed splash is logged and the main window opens; a failed main window still dismisses the splash; `onShown` only after a window opened.
- `packages/zanshin_ui/lib/src/controls/zs_chip.dart` — `warning`: `--warn` tag glyph before the ✕, tooltip and semantics hint.
- `app/lib/l10n/*` — `settingsImmutableChipTag`, `settingsRemoteRowPush`.
- Stand-ins `app/test/helpers/fake_projects_environment.dart` (records bytes and roots, stores nothing, unset refuses a missing key), `fake_settings_reads.dart` (refuses unregistered revsets, offers `c++20`, `countGate`), `settings_rig.dart` (`listWrites`).
- Tests: `settings_window_test`, `immutable_heads_test`, `settings_config_file_page_test`, `settings_remotes_group_test`, `zanshin_boot_sequence_test`, `graph_actions_test`, `zs_chip_test`, new `settings_real_worker_test` (real worker, C2).
- DS repo files: Chip and ImmutablePage sources, prompts, css, bundle, card, readme.

**Review findings.** 44 findings: 5 patched (all low: three missing witnesses, the unread `configCallRoots`, the `tomlString` doc), 4 deferred (DS publish, Marionette run, DS demo's old quoting rule incl. its sentence spelling, a possibly half-opened splash — maybe-false, medium if true), 35 rejected with reasons in the Review Triage Log.

**Follow-up review recommendation:** false — this first pass patched 0 high and 0 medium entries (5 low).

**Verification.** `cargo make test-app test/features/settings test/app/boot test/features/graph/graph_actions_test.dart test/features/projects test/features/home test/features/graph/graph_real_repo_test.dart test/architecture` — 567 passed; `cargo make --allow-private test-ui` — 530 passed; `test-dart-analyze` and `test-ui-analyze` — 0 findings; `dart format --set-exit-if-changed app packages/zanshin_ui` — 0 changed. No Rust changed, so no cargo, codegen or oracle run. Full gate not run (story-loop gate rule).

**Residual risks.**
- The Marionette run in the real app is not done (task left open): the [UI] check of the Immutable chip and graph waits for Ralph or a later run.
- The DS artifact and canvas are not published; the DS demo still composes chips by the old rule.
- The view model's first project read is not ordered against writes (seen in the real-worker test, outside this change).
- The chip's warning reaches VoiceOver as the semantics hint, which macOS reads after a pause.
