---
title: "Closing run after the visual check of Stories 14.134 to 14.137: the lines through a missing project"
type: bugfix
ticket: ''
created: '2026-12-19'
status: built
baseline_revision: '58cffd544f576a9f2580bcc5e0faa6a330eaa9ce'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment, project-rules, design-and-wording]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - .claude/skills/story-loop/run-rules.md
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md
  - _bmad-output/initiative-zanshin/glossary.md
  - _bmad-output/implementation-artifacts/design_system/components/content/ProjectRow.prompt.md
warnings: []
deferred:
  - summary: >-
      The pictures of `catalogue_pictures.py` can lose a line that is one pixel of the screen thick, so a look at them
      can report a defect that the app does not have.
    evidence: |-
      Marionette draws the window at the screen's own size and then makes the picture at most 2000 pixels wide
      (`maxScreenshotSize` in its configuration, which `app/lib/src/app/zanshin_marionette.dart` does not set). On a 2x
      screen the catalogue's window was about 2420 wide, so about 4840 pixels became 2000. After the fix of this run,
      the pictures of `projects/projects-window/tree` still show hardly a line through the name, and those of
      `projects/projects-window/close-prompt` hardly one through the path. Unscaled pictures of the same moment show
      all four lines. A way that worked here: `ext.flutter.inspector.screenshot` of the use case's widget, with
      `maxPixelRatio` 2, gives an unscaled picture. Other ways are a larger `maxScreenshotSize` in debug builds, or a
      catalogue window of at most 1000.
    location: >-
      .claude/skills/story-loop/catalogue_pictures.py
    severity: low
    resolved: >-
      2026-12-19 — fixed: the script takes the use case through `ext.flutter.inspector.screenshot`. Both lines show in
      `projects/projects-window/tree`.
---

<intent-contract>

## Intent

**Problem:** One item of the visual check. In the Projects window, a project whose folder is missing must have its name and its path struck through, but the pictures of the catalogue show only one of the two lines. The lines are drawn too thin: 0.44 pixels for the name and 0.26 for the path on a 1x screen.

**Approach:** Both lines are one pixel of the screen thick, on a 1x and on a 2x screen. That is how a browser draws the `text-decoration-thickness:.5px` of the design system. Nothing else in the row changes.

</intent-contract>

## Implementation Notes

Oneshot: one value in one widget and its test.

- The item is real, and its likely cause is right. Flutter's `decorationThickness` is a factor of the font's own strikeout line: 140/2048 em in Inter, 50/1000 em in JetBrains Mono (`yStrikeoutSize` in their `OS/2` tables). With the factor .5 the line is .444 thick at 13 px Inter and .263 at 10.5 px mono. Measured in unscaled pictures of the catalogue before the change, as a share of the full color over all rows of the line: name .43 and path .24 at 1x, name .86 and path .51 at 2x.
- The pictures of `catalogue_pictures.py` are not at 1x. The catalogue ran on a 2x screen, in a window about 2420 wide, and Marionette makes every picture at most 2000 pixels wide. This reduction loses a thin line, depending on where it falls, so one of the two was gone there. In an unscaled picture both lines are there, but too pale to see at 1x.
- `_strike` gives both lines the `.5px` of the design system, but at least one pixel of the screen, from `MediaQuery.devicePixelRatioOf`. At Actual Size that is one pixel on a 1x and on a 2x screen. With Zoom the line grows like the text. The fonts' own line is a constant for each text, because Flutter has no call that returns it.
- The CSS and the card of the design system stay as they are. The app now draws what they say.
- The test measures the drawn line with the real fonts. It is in `projects_tree_test.dart`, because the fonts stay loaded for the rest of a test file, and the tests of `projects_window_test.dart` use the test font.

Files: `app/lib/src/features/projects/projects_tree.dart`, `app/test/features/projects/projects_tree_test.dart`.

## Plan Change Log

## Review Triage Log

### 2026-12-19 — Review pass

The lenses read the diff before the fixes. In that diff a line was always one pixel of the screen thick, also with Zoom.

- verdicts: 19 findings — high 0, medium 0, low 11, false 6, maybe-false 2
- findings:
  - `[low]` `[reject]` (blind-hunter) The line is not placed on the pixel grid, so on a 1x screen it is spread over two rows of pixels and pale. — It is spread, but not pale. Measured at 1x, the stronger row has 68 % of the full color for the name and 66 % for the path, before the change 30 % and 17 %. Both lines are plain in the picture. Placing them needs a painter of our own in place of the text's decoration.
  - `[maybe-false]` `[reject]` (blind-hunter) The factor is wrong for characters that Inter or JetBrains Mono lack, so the line changes its thickness there. — Not checked. A picture of a name with such characters would settle it. If it is true, it was so before the change, and an Inter character in the path has a line of 1.37 px. The line still shows, so it would be low.
  - `[low]` `[patch]` (blind-hunter) Zoom is not tested, and the comment about the browser is not true at 150 % on a 2x screen. — The line is now `.5px`, but at least one pixel of the screen. The comment says so, and the test has a case for 150 % on a 2x screen.
  - `[low]` `[reject]` (blind-hunter) The search highlight and the error in a revset have the same mix-up: `decorationThickness: 1.5` where the design system has 1.5px. — True for the highlight, read in the code. Calculated, its line is 1.33 px in Inter and .94 px in mono, so it shows, and nobody sees the difference. The fix needs a factor for each font. For the error in a revset the design system names no thickness. The prompt of this run allows only its item.
  - `[low]` `[patch]` (blind-hunter) No test says that a project that is there has no line. — The test has such a project, with 0 as its thickness.
  - `[false]` `[reject]` (blind-hunter) The factor takes the text's size from another place than the text, so a change of one makes the thickness wrong unseen. — It is seen: the test measures the line of the text as it is drawn, and fails.
  - `[false]` `[reject]` (blind-hunter) `_strike` works for every project, although only a missing one needs it. — Nothing bad comes of it. Before the change, too, each row built this style, with `TextDecoration.none`.
  - `[false]` `[reject]` (blind-hunter) Somebody who updates a font gets no hint that the constants change with it. — The test loads the bundled font files and fails. The value holds at the weight of the name, 500: the test measures 1.
  - `[low]` `[patch]` (blind-hunter) The test is called "a 1.0x screen", its comment does not say why it loads the fonts, and it takes the line's color as opaque without saying so. — The names and both comments say it now.
  - `[low]` `[reject]` (edge-case-hunter) The line is spread over two rows of pixels on a 1x screen. — The first finding again.
  - `[maybe-false]` `[reject]` (edge-case-hunter) Characters from another font have a line of another thickness. — The second finding again.
  - `[false]` `[reject]` (edge-case-hunter) The test adds up the rows of pixels, so a spread line passes. — The sum is the thickness, which is what the code sets. Wherever a line of one pixel falls, one row has at least half of it.
  - `[low]` `[patch]` (edge-case-hunter) The comment says that a browser draws the line like this, but a browser puts it on whole pixels. — The comment no longer speaks of a browser.
  - `[low]` `[reject]` (verification-gap) The search highlight has the same mix-up. — The fourth finding again. The lens found no gap in the tests.
  - `[low]` `[defer]` (intent-alignment) The pictures of the catalogue, from which the item came, still show only one of the two lines. — True, and a fault of the pictures: Marionette reduces them from about 4840 to 2000 pixels. Unscaled pictures show both lines. It is in `deferred:`, because the fix is in the script of the story loop.
  - `[low]` `[reject]` (intent-alignment) The line has no fixed place between two pixels, and the test paints one place for each screen. — The first finding again.
  - `[false]` `[reject]` (intent-alignment) The test goes through neither the Projects window nor a use case, and only through one theme. — The window shows the same widget. Its pictures in both use cases and both themes were measured without scaling.
  - `[false]` `[reject]` (intent-alignment) The plan has no result and no witnesses yet. — It was not finished when the lens read it. This names no defect in the code.
  - `[low]` `[patch]` (design-and-wording) The line does not grow with Zoom, against "Density and zoom" in `readme.md`. — The third finding again.

The lens `project-rules` reported no finding.

## Verification

**Commands:**
- `cargo make test-app test/features/projects/projects_tree_test.dart` -- expected: all pass
- `cargo make test-app test/features/projects test/widgetbook` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the touched Dart files -- expected: no change

**Manual checks (if no CLI):**
- Pictures of `projects/projects-window/tree` and `projects/projects-window/close-prompt` in light and dark, unscaled at 1x and 2x: "old-prototype" and its path are both struck through, as in the example of `components/content/content.card.html`.

**Outcomes** (2026-12-19, on the final code unless it says otherwise):

- `cargo make test-app test/features/projects/projects_tree_test.dart` -- 17 passed
- `cargo make test-app test/features/projects test/widgetbook` -- 1311 passed
- `cargo make --allow-private test-dart-analyze` -- 0 findings
- `dart format --set-exit-if-changed` on both Dart files -- no change
- Unscaled pictures of both use cases at 2x, light and dark -- both lines show. Their thickness, as a share of the full color over all rows of the line, is .97 pixels or more
- The same at 1x -- both lines show, .95 pixels or more. For these pictures the catalogue laid out as on a 1x screen, through an edit that was taken back at once. They are from before the review fix, which changes nothing at 1x
- The rendered example of the card, "old-experiment" on a 2x screen -- two thin lines of the same strength, as in the app now
- The pictures of `catalogue_pictures.py` -- still one line of two, see `deferred:`
- No Rust, FFI or schema file changed. The full gate was not run (gate rule)

**Witnesses:**

`app/test/features/projects/projects_tree_test.dart`, "only a missing project's name and path are struck through, …", which measures the drawn lines in pixels:

- "… 1.0 px thick on a 1x screen", with the old factor .5: `Expected: {'gone': <1.0 (±0.05)>, '~/code/gone': <1.0 (±0.05)>} Actual: {'gone': 0.4470588235294118, '~/code/gone': 0.25882352941176473}`
- "… 1.0 px thick on a 2x screen", with the old factor: `Actual: {'gone': 0.8901960784313725, '~/code/gone': 0.5215686274509804}`
- "… 1.5 px thick on a 2x screen at 150 %", with the old factor: `'~/code/gone': <1.5 (±0.05)>`, actual `0.7843137254901961`. With a line of always one pixel, as before the review: actual `1.003921568627451`
- The project "here" in the same test has no line before and after. It guards the condition that moved into `_strike`

## Auto Run Result

Status: built

**Summary:** The one item is fixed. The name and the path of a project whose folder is missing are both struck through, on a 1x and on a 2x screen.

1. A project whose folder is missing shows only one of its two lines: **fixed**. Both lines are now as thick as the design system says, .5, but at least one pixel of the screen. Before, the line was .44 pixels thick through the name and .26 through the path on a 1x screen, because Flutter takes the value as a factor of the font's own line.

**The pictures of the story loop still show one line of two.** That is a fault of the pictures. Marionette draws the window at 2x and then reduces the picture to 2000 pixels, here to about 41 %, which loses a thin line. Unscaled pictures show both lines. The item in `deferred:` says how to take such a picture.

**Files changed:**

- `app/lib/src/features/projects/projects_tree.dart` -- `_strike` gives each of the two lines its thickness, from the screen's pixel ratio and the font's own line
- `app/test/features/projects/projects_tree_test.dart` -- a test that measures the drawn lines at 1x, at 2x, and at 2x with Zoom at 150 %

**Review:** 19 findings of six lenses. Patched: 4 entries, all low (the line grows with Zoom; the comment about the browser; a project without a line in the test; the test's names and comments). Deferred: 1 entry, low, the pictures of `catalogue_pictures.py`. Rejected: 13 findings, with their reasons in the triage log (the line between two rows of pixels, three times; characters from another font, twice; the search highlight, twice; the size in the factor; `_strike` for every project; the font constants; the sum in the test; the surface of the test; the unfinished plan).

**Follow-up review:** not recommended. All patched entries were low.

**Verification:** the checks and their outcomes are above. The full gate was not run (gate rule of the loop).

**To look at:** `projects/projects-window/tree` and `projects/projects-window/close-prompt`, the project "old-prototype". Nothing must be clicked. Look at the window itself or at an unscaled picture.

**Residual risks:**

- A character that Inter or JetBrains Mono lacks, such as a Chinese one, comes from another font, and its piece of the line may be thicker or thinner. This was not tried.
- The search highlight in the graph takes its thickness in the same wrong way (`app/lib/src/features/graph/graph_search_highlight.dart:55`). By calculation its line is .94 to 1.33 thick instead of 1.5. It shows, so it was left alone.
