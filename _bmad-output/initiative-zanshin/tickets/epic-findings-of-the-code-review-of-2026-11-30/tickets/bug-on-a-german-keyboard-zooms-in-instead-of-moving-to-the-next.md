---
id: 91
type: bug
title: "On a German keyboard, ⌘´ zooms in instead of moving to the next window [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: []
refined: true
hitl: false
risk: low
---

# On a German keyboard, ⌘´ zooms in instead of moving to the next window [fix] [UI]

## Description

*(Added 2026-12-11, Ralph — seen in his app check of Bug 14.90, with a screen recording.)*

On a German input source, ⌘´ is the Mac's "Move focus to next window" (⌘` on a US keyboard). In Zanshin, pressed on
the MacBook's built-in keyboard, it often zooms the app in one step instead (Settings › General › Zoom shows 150%), and
the window order stays. ⇧⌘´ moves back as expected. Ralph switches input sources often (US on his programmable
keyboard, German on the MacBook's), so both must keep working.

**Reproduction.**
1. Select the German input source; open two or three of Zanshin's windows.
2. On the built-in keyboard press ⌘´ (⌘ plus the key right of ß).

**Observed.** The zoom rises one step; no other window comes to the front. In Ralph's recording, ⌘ on the real
keyboard plus ´ clicked on the on-screen keyboard moves to the next window; both keys on the real keyboard zoom in.

**Expected.** The next of Zanshin's windows comes to the front, and the zoom stays.

**Cause hypothesis (verified in code; the link to the recording inferred).** The app-wide Zoom In handler takes a key
down whose logical key is `equal` with ⌘ and no other modifier, and reports it handled. The macOS engine gives a key
whose characters are all dead keys the logical key of the US layout at that position; on the German layout the ´ key
is a dead key with and without Shift and sits at the US `=` position, so ⌘´ reaches Flutter as ⌘=. Because the handler
keeps the key, AppKit never runs its window cycling. Why a click on the on-screen keyboard reaches macOS first is not
known.

## Requirements

1. **It is reproduced first** (R3; epic C1)
   **Given** the German input source
   **When** the story starts
   **Then** the plan records the key event Flutter receives for ⌘´ (logical key, character) and that the Zoom In
   handler takes it

2. **⌘´ leaves the zoom alone on a German layout** (R3)
   **Given** the German input source
   **When** the user presses ⌘´
   **Then** the zoom keeps its value

3. **⌘´ moves to the next window on a German layout** (R3)
   **Given** the German input source and several of Zanshin's windows
   **When** the user presses ⌘´
   **Then** macOS brings the next of Zanshin's windows to the front

4. **⌘= still zooms in on a US layout** (R3)
   **Given** the US input source
   **When** the user presses ⌘=
   **Then** the zoom rises one step

5. **The menu's zoom shortcuts stay** (R3)
   **Given** either input source
   **When** the user picks View › Zoom In, Zoom Out or Actual Size, or presses their shortcuts
   **Then** the zoom changes as it does today

## Boundaries

- Must not change: the zoom steps; Bugs 14.86, 14.88 and 14.90 (window order and keys around confirmations and
  closes); what ⇧⌘´ does.
- Non-goal: why the on-screen keyboard's click reaches macOS first.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2, decision of 2026-12-10 (the Mac way)
- related — 14.90; Story 11.20 (zoom)

## Notes

- Evidence: Ralph's screen recording of 2026-12-11 (on his Desktop, not in the repo): ⌘ real plus ´ on the on-screen
  keyboard moves to the next window; ⌘´ on the real keyboard zooms to 150%.
- Code pointers: `bindWindowZoom` in app/lib/src/features/window/window_zoom_box.dart (the ⌘= handler, keyed on
  `LogicalKeyboardKey.equal`). Engine: engine/src/flutter/shell/platform/darwin/macos/framework/Source/FlutterKeyboardManager.mm
  in the Flutter SDK (`isEascii`, line 39; the layout map, lines 328–370; SDK of 2026-12-01).
- Witnesses: a Flutter test that a ⌘ key down with logical key `equal` but a character other than `=` (the German ´
  dead key) is not taken by the Zoom In handler, while ⌘= with the character `=` still is; seen failing before the
  change. Requirement 3 needs AppKit to receive the key Flutter does not handle; the plan says how that is shown or
  that it rests on the check on the real screen.
- Check on the real screen (Ralph): German input source, built-in keyboard, ⌘´ moves to the next window and the zoom
  stays; with the US input source ⌘= zooms in.
