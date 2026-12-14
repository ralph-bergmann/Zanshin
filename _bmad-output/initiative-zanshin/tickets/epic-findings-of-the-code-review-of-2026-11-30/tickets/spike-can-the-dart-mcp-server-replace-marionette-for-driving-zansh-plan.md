---
title: 'Can the Dart MCP server replace Marionette for driving Zanshin, and what must the app contain for it?'
type: chore
ticket: '109'
created: '2026-12-14'
status: done
baseline_revision: 'da69c08c9eb796a82e9d99ff26c54e1b0a7cc10c'
risk: low
context:
  - _bmad-output/project-context.md
---

# Spike: the Dart MCP server instead of Marionette

## Answer

Flutter Driver (way B) cannot replace Marionette. It does not find Zanshin's controls by `identifier`, has no right-click and no keys, and photographs only one window. As it comes, it also stops typing by hand.

Calling Marionette's extensions through the Dart MCP server (way C) works for every task that works today. It costs comfort: screenshots arrive as text, and every call needs an isolate id.

The log is no longer needed to connect: `listDtdUris` finds every running app.

**Recommendation: keep way A, and connect with `listDtdUris`.** Use way C when the Marionette server is missing or does not match the app's `marionette_flutter`. No code changes.

**Ralph's decision (2026-12-14):** way A. He also said yes to the new "Running apps" wording; it is in his CLAUDE.md.

## How it was tried

On 2026-12-14, with Flutter 3.52.0-0.1.pre (5a1b24f9ad), `marionette_flutter` 0.7.0, and debug builds on macOS. The app ran from throwaway copies with their own bundle id, their own home folder and a small jj repo. "Typed by hand" means real key presses sent by macOS (computer use), not text set by a driver.

## The tasks in the three ways

| Task | A: Marionette | B: Flutter Driver | C: Marionette through `vm_service` |
|---|---|---|---|
| Tap by `identifier` | works | **fails**: no finder for it. The identifier given as a key: "Timed out waiting for Flutter Driver response." Keys, texts, types and semantics labels work | works |
| Type into a field | works | works only with text emulation on, see below. The field must be tapped first | works |
| Shortcut | Escape works. ⌘F **fails**: it belongs to the macOS menu, and Marionette's keys only reach Flutter. ⌘, **fails**: `Unknown key "comma"` | **no command** for keys | Escape works. The other two were not repeated, as the code in the app is the same |
| Right-click menu | works | **no command** | works |
| Scroll | works: Settings, catalogue list, graph | works in Settings and in the catalogue list. In the graph it answers with success, but **the graph does not move** (2 of 2) | works: Settings and catalogue list |
| Screenshot of the second window | works when Settings was opened from the Projects window. Opened from the project's menu, Settings is **missing** (3 of 3, log: "Physical size is empty") | **never**: only the project window | as A. The picture is base64 text of about 2 million characters and must be decoded with `jq` and `base64` |
| Tap in the second window | works | works | works |
| Catalogue: `zanshinCatalogue.open` | works | works, through `vm_service` | works |
| Catalogue: tap, type, scroll | works | works | works |
| List of what can be tapped | works, with identifiers and keys. `ancestor_keys` limits it to one window | **no list**. The widget tree has 160,000 characters for one window and no identifiers | works. Only an error case and the arguments were tried, not a full list |
| After a hot restart | connect again | not tried | ask `getVM` for the new isolate id. The old one answers `Sentinel kind: Collected` |

More about way B:

- With the project menu open, every command with a finder times out, also with the app in front. The driver waits until the app stops drawing frames, and that does not happen. `set_frame_sync` with `false` helps.
- A command that timed out is not cancelled. It stays in the app and runs later: three old taps hit a switch at once when it came into view.
- The title of a graph card is not found by its text.
- An unknown widget and a busy app give the same message, the timeout.

More about way C:

- `callMethod` needs the id of the `main` isolate, from `getVM`. Without it the answer is `Unknown method`.
- The raw parameter names differ from Marionette's tools, for example `focused` instead of `focused_element`. They are only in Marionette's source.

In all three ways:

- When nothing of the app is visible, Flutter stops painting. This happens when all its windows are covered, and when the screen is locked while the app runs (measured: 10 of 10 pictures were old). Taps and text still work, but screenshots show the old picture. A `hot_reload` paints one frame and keeps the state; after it the picture was right. Bringing the app to the front (`open <path of the .app>`) helps only when the screen is not locked.
- Success means "sent". Marionette also reports success for a control that is scrolled out of view, where nothing happens. Way B reports an error there.
- Computer use's `app_screenshot` shows every window correctly, including Settings. It needs Ralph's permission for the app once per session.

## Typing by hand in the four cases

| Case | Typed `d`, `e` | `enter_text` |
|---|---|---|
| 1. Driver off (Marionette on) | `de` arrives | Marionette's own works |
| 2. Driver on, as it comes | **nothing arrives**, and there is no cursor in the field | works |
| 3. Driver on, `enableTextEntryEmulation: false` | `de` arrives | **fails**: "Text emulation is disabled. You can enable it using `FlutterDriver.setTextEntryEmulation`." |
| 4. Case 2, then switched off with `set_text_entry_emulation` | `de` arrives | fails as in case 3. Switched on, it works again |

Case 3 was also tried in the catalogue, with the same result. So the colleague is right about the driver as it comes. Case 3 avoids the problem: switch the emulation on, call `enter_text`, switch it off.

## What way B would need in the app

- `flutter_driver` as a dev dependency.
- An entry file of its own, `app/test_driver/app.dart`, that calls `enableFlutterDriverExtension(enableTextEntryEmulation: false)` and then `app.main()`.
- A condition in `app/lib/main.dart`, because an app has only one binding: with `--dart-define=ENABLE_FLUTTER_DRIVER=true`, Marionette must not start.
- The catalogue's `main.dart` is already outside `lib/` and can switch by itself.

This worked in the copy. Without the define, Marionette started as before.

## Connecting without the log

It works with plain `flutter run`, without `--print-dtd`:

1. `dtd` with `listDtdUris` lists every running app with its working directory, process id and start time.
2. `dtd` with `connect` and that URI answers with the app's VM service URI.
3. Marionette connects with that VM service URI.

The app and the catalogue ran at the same time from two folders, and the working directory told them apart. Their app names are the same. Two runs from the same folder differ only by process id and start time; this was not tried.

The list is empty until the app has started. The entries are kept in the user's home folder, so a `flutter run` started with another `HOME` is probably not found. This was not tried: the copies changed `HOME` inside the app instead.

## Proposed wording for "Running apps" in Ralph's CLAUDE.md

Replaces steps 1 and 3 of "Start and connect". Step 2 (pure Dart apps) stays, as it was not tried.

> 1. Flutter app → find the device id with `flutter devices`, then start the app via Bash in the background: `flutter run -d <device id>` plus the project's flavor and flags. Stop the background task to stop the app.
> 3. Connect before you use any tool on a running app → `dtd` with `listDtdUris`, then `connect` with the URI whose working directory is the app's folder. If two apps run from the same folder, compare the start time. Do not read the URI from the log. `connect` returns the app's VM service URI. The list is empty until the app has started.

To add to the list "Then choose the tool by purpose":

> - A screenshot shows an old picture → nothing of the app is visible, because its windows are covered or the screen is locked. Call `hot_reload`, then take the screenshot again.
> - The marionette server is missing or does not match the app → call `ext.flutter.marionette.<name>` with `vm_service` and `callMethod`. Get the `isolateId` of `main` from `getVM`, again after each hot restart.

## Not covered

- Why Marionette sees no size for Settings when it is opened from the project's menu. It may be worth a report to Marionette.
- Why the app keeps drawing frames while the project menu is open.
- Profile and release builds (non-goal).
