# Rules for a run of the story loop

These rules apply to every run whose prompt names this file: a story run, a closing run, a follow-up review, a fix-up
run, and a run that resumes one of them. Where `bmad-build-auto` or `CLAUDE.md` says something else, this file wins.
Where your prompt says something else, the prompt wins. The subagents of a run follow the rules too, but leave the
visual check and the review log to the run itself.

## Checks instead of the full gate

Not for a fix-up run, which must run the full gate. Its follow-up review uses these checks again: the loop runs the gate
after it.

Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`,
`cargo make test-full` or `cargo make coverage`. The story loop runs it once after its last story. This overrides
CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps. Run the checks that the change
reaches instead:

- **For each touched crate:**
  - `cargo test -p <crate>`, and the affected tests of the crates that depend on it. `--test <name>` selects one test
    target. In `zanshin-jj` and `zanshin-ffi` all integration tests are the target `it`, so `--test it <module>::`
    selects one test file.
  - `cargo clippy -p <crate> --all-targets -- -D warnings` and `cargo fmt --all --check`
- **When the FFI or the schema changed:** `cargo make codegen`. Commit what it generates.
- **When a jj verb changed:** the parity oracle, `cargo test -p zanshin-parity --test oracle`
- **For each touched Dart package:** `dart format --set-exit-if-changed`, the analyze step, and the tests that the
  change reaches, also those in packages that use it. The analyze step runs the analyzer plugins and fails on every
  finding.

  | Package | Tests | Analyze step: `cargo make --allow-private …` |
  |---|---|---|
  | `app` | `cargo make test-app <path>` | `test-dart-analyze` |
  | `packages/zanshin_core` | `cargo make test-core <path>` | `test-core-analyze` |
  | `packages/zanshin_ui` | `flutter test` | `test-ui-analyze` |
  | `packages/zanshin_settings` | `flutter test` | `test-settings-analyze` |
  | `packages/zanshin_shell` | `flutter test` | `test-shell-analyze` |
  | `packages/zanshin_shell_platform_interface` | `flutter test` | `test-shell-pi-analyze` |
  | `packages/zanshin_shell_macos` | `flutter test` | `test-shell-macos-analyze` |

  The paths are relative to the package. In `app` and `zanshin_core`, a plain `flutter test` or `dart test` fails every
  test that starts a real worker.

Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its
outcome under the plan's `## Verification`.

## Witnesses

`_bmad-output/project-context.md` says under "What a test must prove" which change needs a test that failed without it,
and what makes such a test a good one. List each of these tests under "Witnesses" in the plan's `## Verification`: its
name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments,
documents) says so there in one line.

## Standing decisions

- There is no ledger any more. When a ticket or its epic file tells you to record there that you could not reproduce a
  finding, write that under `## Auto Run Result`, with the reason. A defect or a result for later goes into the plan's
  `deferred:` list, as a map with `summary`, and with `evidence` where there is one.
- Matching the jj CLI's observable behavior is never a decision for Ralph (Ralph, 2026-10-23): do it.
- A change of the design system goes into the files under `_bmad-output/implementation-artifacts/design_system/` and
  nowhere else. A changed `.jsx` also needs its block and its hash in `_ds_bundle.js`: section E of the skill
  `design-artifacts` says how. The loop publishes the files after its gate.

## Documents

`_bmad-output/project-context.md` lists the project's standing documents at its top. You may change the design rules and
cards of the components that you change, and every document that the ticket, or an item in your prompt, names. Put any
other correction of a standing document into `deferred:`, with the document, the section and the exact new text.

Never edit an epic or ticket file: that is the loop's job. `tickets.py note` is allowed where BMad says so.

## Background work

BMad says that nothing can wake a run which ends its turn. Here that is wrong: a command or a subagent that you left in
the background wakes you when it finishes (tested on 2026-12-18).

- You may start what must keep running while you work, and you may wait in the background for a command that runs longer
  than one tool call is allowed to. You may end your turn while it runs. What you write then is not your report: say
  only what you wait for.
- Launch subagents as BMad says, all of one step in one message, and wait for their reports.
- Never wake a subagent with `SendMessage`, also not for a review fix, where BMad says so. Make the fix yourself, or
  give it to a new subagent with the Agent tool. Claude Code does not count a subagent that you woke as running work. It
  asks for your report as soon as you end your turn, and the loop then gets a report of unfinished work (seen on
  2026-12-19).
- Stop everything you started before you give your report. The loop reads only that one report, and a process you forgot
  would wake you again after it. If you cannot stop something, name its process id in the report.
- Stop only what you started, by its task or process id, never by its name. Ralph may have the same program open.
- Of Zanshin, start only the catalogue, never the app itself. The app writes into the window frames and the settings
  that Ralph uses.

## Visual check

A run that changes something the user can see must look at it before it finishes. Enter this check in the plan's
`## Verification` as a manual check, so that it is repeated after review fixes.

The catalogue is our Widgetbook (`app/widgetbook/main.dart`). Each use case in it shows a widget in certain states and
has a path, such as `controls/switch/state-matrix`. The card of a component is its `*.prompt.md` file in
`_bmad-output/implementation-artifacts/design_system/components/`.

1. Start the catalogue in the background, as `_bmad-output/project-context.md` says under "Looking at the UI". Its
   output names the address of the VM service.
2. Take a picture, in light and in dark, of every use case that shows a widget you changed. For a widget that many
   others use, its own use cases are enough. What shows only after a click or a key press needs Marionette, which that
   section describes as well.

   ```bash
   python3 -I .claude/skills/story-loop/catalogue_pictures.py <address> <a folder in your scratchpad> <use case path> …
   ```
3. Look at each picture, compare it with the card of its component, and fix what is wrong. After a fix, call
   `hot_reload` and take the picture again. If the fix does not show, start the catalogue anew: a hot reload does not
   run initializers again.
4. The script reports an old picture when the catalogue drew nothing, because its window is covered or the screen is
   locked. Call `hot_reload` and take a new one. If that one is old as well, write "visual check not done" and the
   reason under `## Auto Run Result`, and go on. The check has not passed then, but it has not failed either: do not
   halt.
5. Under `## Auto Run Result`, list the path of each of these use cases, with what one must click or press in it, and
   what shows only in the whole app. The loop looks at the use cases again, and Ralph looks at the rest.

## Findings of our two reviewers

This concerns findings that came from `project-rules` or `design-and-wording` and from no other reviewer. Route them as
step 4 of bmad-build-auto says, with these differences:

- **Any run:** where two written rules contradict each other, leave the code as it is and choose `defer`. Name both
  places and write "for Ralph".
- **A story run and its follow-up passes:** never choose `bad_plan` or `intent_gap`. Choose `defer` instead: the item
  names the rule with its document and section, the place, and what the fix must do. The closing run fixes it, except in
  `project-context.md`, the architecture document and the glossary: such a correction goes to Ralph. Write the item into
  `deferred:` also when another finding sends this pass back to the plan. Step 4 would leave it out then, and the next
  pass would take it as settled.
- **A closing run, a fix-up run and their follow-up passes:** never choose `intent_gap` for a broken rule, because the
  rule says what the code must do.

## Review log

Put the reviewer's id into each row of the `## Review Triage Log`, in parentheses, without backticks, right behind the
two tags. The loop counts with it how many findings of each reviewer were kept and rejected.

```markdown
- `[medium]` `[defer]` (project-rules) <finding summary> — <evidence>
```
