// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data' show ByteData;
import 'dart:ui' as ui show Image;

import 'package:flutter/gestures.dart' show HitTestResult, PointerDeviceKind, kSecondaryButton;
import 'package:flutter/rendering.dart' show RenderParagraph, RenderRepaintBoundary, RendererBinding;
import 'package:flutter/semantics.dart' show SemanticsAction, SemanticsNode;
import 'package:flutter/services.dart' show LogicalKeyboardKey, SystemChannels;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:zanshin/src/features/graph/diff_selection_content.dart' show DiffSelectionContent;
import 'package:zanshin/src/features/graph/diff_selection_scope.dart' show emptyLineStandIn;
import 'package:zanshin/src/features/graph/diff_text_lead.dart' show DiffTextLead;
import 'package:zanshin/src/features/graph/diff_word_marks.dart';
import 'package:zanshin/src/features/graph/inspector_check_reveal.dart';
import 'package:zanshin/src/features/graph/inspector_diff_hunk.dart' show HunkPartPicked, InspectorPartSource;
import 'package:zanshin/src/features/graph/inspector_diff_view.dart';
import 'package:zanshin/src/features/window/installed_code_fonts.dart';
import 'package:zanshin/src/features/window/window_zoom_box.dart' show WindowZoomBox;
import 'package:zanshin/src/l10n/strings.dart';
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart' show DiffLayoutSetting, DiffWhitespaceSetting, GeneralSettings;
import 'package:zanshin_shell/zanshin_shell.dart' show ScrollerStyle, ShellTheme;
import 'package:zanshin_ui/zanshin_ui.dart'
    show
        ZI,
        ZanshinIcon,
        ZsAppearance,
        ZsCheckbox,
        ZsColors,
        ZsMenuButton,
        ZsMenuController,
        ZsMenuEntry,
        ZsMenuHeader,
        ZsMenuItem,
        ZsMenuNote,
        ZsMenuSeparator,
        ZsMetrics,
        ZsScrollArea,
        ZsShellScope,
        ZsTheme,
        ZsType;

import '../../helpers/icon_registry.dart';
import '../../helpers/jj_marker.dart';
import '../../helpers/peek_ids.dart' show answerClipboard;
import '../../helpers/shell_host.dart';
import '../../helpers/word_marks.dart';

void main() {
  setUpIconRegistry();

  group('diffUnchangedRows (Story 10.43)', () {
    /// Context lines [from] to [to] (1-based, inclusive) with equal numbers.
    List<HunkLine> context(int from, int to) => <HunkLine>[
      for (var n = from; n <= to; n++) _line('${'$n'.padLeft(5)} ${'$n'.padLeft(4)}|c$n'),
    ];

    /// A row as text: `L<left>` a line, `G<from>-<to>[t][b]` an unchanged gap row (0-based, half-open).
    List<String> shape(List<DiffRow> rows) => <String>[
      for (final DiffRow row in rows)
        switch (row) {
          DiffLineRow(:final HunkLine line) => 'L${line.left ?? '-'}',
          DiffUnchangedRow(:final int from, :final int to, :final bool top, :final bool bottom) =>
            'G$from-$to${top ? 't' : ''}${bottom ? 'b' : ''}',
          DiffGapRow() => 'W',
        },
    ];

    final Hunk first = _hunk(context(1, 8), before: (start: 0, end: 8));
    final Hunk second = _hunk(context(16, 24), before: (start: 15, end: 24));
    List<List<DiffRow>> rowsOf(List<Hunk> hunks) => <List<DiffRow>>[for (final Hunk hunk in hunks) exactRows(hunk)];

    test('two hunks of a 120-line file: no top gap, 7 lines between, 96 at the bottom', () {
      final List<({List<DiffRow> rows, bool gapBefore})> result = diffUnchangedRows(
        rowsOf(<Hunk>[first, second]),
        anchors: <Hunk>[first, second],
        leftLineCount: 120,
      );
      expect(shape(result.first.rows), <String>[for (var n = 1; n <= 8; n++) 'L$n']);
      expect(result.first.gapBefore, isFalse);
      expect(shape(result[1].rows), <String>['G8-15', for (var n = 16; n <= 24; n++) 'L$n', 'G24-120b']);
      expect(result[1].gapBefore, isTrue);
      final gap = result[1].rows.first as DiffUnchangedRow;
      expect((gap.count, gap.key, gap.end), (7, 8, 15));
      expect((result[1].rows.last as DiffUnchangedRow).count, 96);
    });

    test('a top gap; a pure addition anchors at its before.start; an added file (no left lines) has none', () {
      final Hunk added = _hunk(<HunkLine>[_line('+        6|{+new+}')], before: (start: 5, end: 5));
      final List<({List<DiffRow> rows, bool gapBefore})> result = diffUnchangedRows(
        <List<DiffRow>>[exactRows(added)],
        anchors: <Hunk>[added],
        leftLineCount: 9,
      );
      expect(shape(result.single.rows), <String>['G0-5t', 'L-', 'G5-9b']);
      expect(
        shape(
          diffUnchangedRows(<List<DiffRow>>[exactRows(added)], anchors: <Hunk>[added], leftLineCount: 0).single.rows,
        ),
        <String>['L-'],
      );
    });

    test('a hole inside a hunk is a gap too', () {
      final Hunk holed = _hunk(<HunkLine>[...context(1, 3), ...context(7, 8)], before: (start: 0, end: 8));
      expect(
        shape(diffUnchangedRows(rowsOf(<Hunk>[holed]), anchors: <Hunk>[holed], leftLineCount: 8).single.rows),
        <String>['L1', 'L2', 'L3', 'G3-6', 'L7', 'L8'],
      );
    });

    test(
      'open: down lines join the row above, up lines the row below, the count shrinks; opened whole the row goes',
      () {
        final List<HunkLine> read = context(9, 15);
        List<String> opened(DiffGapOpen open) => shape(
          diffUnchangedRows(
            rowsOf(<Hunk>[first, second]),
            anchors: <Hunk>[first, second],
            leftLineCount: 24,
            open: <int, DiffGapOpen>{8: open},
          )[1].rows,
        ).take(8).toList();
        expect(opened(DiffGapOpen(down: 2, lines: read)), <String>[
          'L9',
          'L10',
          'G10-15',
          'L16',
          'L17',
          'L18',
          'L19',
          'L20',
        ]);
        expect(opened(DiffGapOpen(up: 3, lines: read)), <String>[
          'G8-12',
          'L13',
          'L14',
          'L15',
          'L16',
          'L17',
          'L18',
          'L19',
        ]);
        expect(opened(DiffGapOpen(down: 20, lines: read)).take(8), <String>[
          for (var n = 9; n <= 16; n++) 'L$n',
        ], reason: 'a step past the gap opens it whole');
        final row =
            diffUnchangedRows(
                  rowsOf(<Hunk>[first, second]),
                  anchors: <Hunk>[first, second],
                  leftLineCount: 24,
                  open: <int, DiffGapOpen>{8: DiffGapOpen(down: 2, lines: read)},
                )[1].rows[2]
                as DiffUnchangedRow;
        expect((row.key, row.end, row.from, row.to, row.count), (8, 15, 10, 15, 5), reason: 'the key stays the gap\'s');
      },
    );

    test('whitespace gap rows hold their lines; an identical-only run no row holds is a gap', () {
      final rows = <DiffRow>[
        ...context(1, 2).map(DiffLineRow.new),
        DiffGapRow(context(3, 5), open: false, hideable: true),
        ...context(6, 6).map(DiffLineRow.new),
        ...context(9, 9).map(DiffLineRow.new),
      ];
      expect(
        shape(diffUnchangedRows(<List<DiffRow>>[rows], anchors: <Hunk>[first], leftLineCount: 9).single.rows),
        <String>['L1', 'L2', 'W', 'L6', 'G6-8', 'L9'],
      );
    });
  });

  group('pairSideBySide (Story 5.10)', () {
    (String?, int?) cell(HunkLine? line, {required bool left}) =>
        (line?.text, line == null ? null : (left ? line.left : line.right));

    test('the jj example shows old line 2454 once, whole, beside its six new lines', () {
      final List<(HunkLine?, HunkLine?)> rows = pairSideBySide(<HunkLine>[for (final s in _jj) _line(s)]);
      expect(rows.map((r) => cell(r.$1, left: true)), <(String?, int?)>[
        ('        .into_inner()\n', 2453),
        ('        .map_err(|err| GitResetHeadError::from_git(err.into_error()))?;\n', 2454),
        (null, null),
        (null, null),
        (null, null),
        (null, null),
        (null, null),
        ('    lock.commit()\n', 2455),
      ]);
      expect(rows.map((r) => cell(r.$2, left: false).$2), <int>[2453, 2454, 2455, 2456, 2457, 2458, 2459, 2460]);
      expect(rows[1].$2!.text, '        .map_err(|err| {\n');
      expect(rows[6].$2!.text, '        .map_err(GitResetHeadError::from_git)?;\n');
      expect((rows[1].$1!.kind, rows[1].$2!.kind), (HunkLineKind.removed, HunkLineKind.added));
      expect(rows.first.$1!.kind, HunkLineKind.context);
      expect(rows[1].$1!.segments.map((s) => s.kind), [SegmentKind.equal, SegmentKind.removed, SegmentKind.equal]);
    });

    test('a block over the limit pairs its removed and added lines row by row', () {
      final List<(HunkLine?, HunkLine?)> rows = pairSideBySide(<HunkLine>[
        for (final s in _block) _line(s),
        _line('-  11     |[-gone-]'),
      ]);
      expect(rows.map((r) => (cell(r.$1, left: true).$2, cell(r.$2, left: false).$2)), <(int?, int?)>[
        (9, 8),
        (10, 9),
        (11, null),
      ]);
    });

    test('a conflict header is one full-width row; under ------- the left side keeps the added runs', () {
      final HunkLine header = _line('#         |------- left base #1 to right');
      final List<(HunkLine?, HunkLine?)> rows = pairSideBySide(<HunkLine>[
        header,
        _line('~   1    1|{+b+}[-z-]'),
        _line('#         |>>>>>>> Conflict ends'),
        _line('~   2    2|[-x-]{+y+}'),
      ]);
      expect(identical(rows.first.$1, header) && identical(rows.first.$2, header), isTrue);
      expect((rows[1].$1!.text, rows[1].$2!.text), ('b\n', 'z\n'));
      expect((rows[3].$1!.text, rows[3].$2!.text), ('x\n', 'y\n'));
    });
  });

  group('diffWordMarks', () {
    List<(String, SegmentKind)> marks(String spec) {
      final HunkLine line = _line(spec);
      return <(String, SegmentKind)>[for (final m in diffWordMarks(line)) (m.range.textInside(line.text), m.kind)];
    }

    test('a changed line always marks both sides\' runs, even without visible unchanged text', () {
      expect(marks(_stepper.first), <(String, SegmentKind)>[
        ('s.functionWizard_save', SegmentKind.removed),
        ('saveLabel', SegmentKind.added),
      ]);
      expect(marks(_jj[1]), <(String, SegmentKind)>[('{', SegmentKind.added)]);
      expect(marks('~   1    1|[-a-]{+b+}'), <(String, SegmentKind)>[
        ('a', SegmentKind.removed),
        ('b', SegmentKind.added),
      ]);
    });

    test('a removed or added line without visible unchanged text keeps only its fill (10.32)', () {
      expect(marks(_jj[2]), isEmpty);
      expect(marks(_block[3]), isEmpty);
      expect(marks(_block.first), <(String, SegmentKind)>[
        ('// The', SegmentKind.removed),
        ('layout', SegmentKind.removed),
        ('device.', SegmentKind.removed),
      ]);
    });

    test('a context line, a header and a line without segments keep none', () {
      expect(marks(_jj.first), isEmpty);
      expect(marks('#         |<<<<<<< Created conflict'), isEmpty);
      expect(
        diffWordMarks(const HunkLine(kind: HunkLineKind.added, text: 'x\n')),
        isEmpty,
        reason: 'segments: []',
      );
    });

    test('CRLF: the mark stops before \\r and \\n; trailing blanks are marked like any run', () {
      final HunkLine crlf = _line('+        1|a{+b\r+}');
      expect(diffWordMarks(crlf).single.range, const TextRange(start: 1, end: 2));
      expect(marks('+        1|x{+  +}'), <(String, SegmentKind)>[('  ', SegmentKind.added)]);
    });
  });

  Widget view(
    FileDiff? diff, {
    DiffLayoutSetting layout = DiffLayoutSetting.unified,
    ZsAppearance appearance = const ZsAppearance(),
    HunkPartPicked? partPicked,
    bool wordMarks = true,
    TextStyle? codeStyle,
    InspectorPartSource? partSource,
  }) {
    final Widget diffView = InspectorDiffView(
      path: 'src/main.rs',
      diff: diff,
      wordMarks: wordMarks,
      error: null,
      onViewedChanged: (_) {},
      layout: layout,
      onLayoutChanged: (_) {},
      partPicked: partPicked,
      onPartToggled: (_) {},
      partSource: partSource,
    );
    return shellHost(
      SizedBox(
        width: 420,
        child: codeStyle == null ? diffView : CodeStyleScope(style: codeStyle, child: diffView),
      ),
      appearance: appearance,
    );
  }

  FileDiff matrix() => _file(
    hunks: <Hunk>[
      _hunk(<HunkLine>[for (final s in _jj) _line(s)]),
      _hunk(<HunkLine>[for (final s in _stepper) _line(s)]),
      _hunk(<HunkLine>[for (final s in _block) _line(s)]),
    ],
  );

  for (final bounded in <bool>[false, true]) {
    testWidgets(
      "a refusal with a diagram of jj's: the marker stands under the part it marks, VoiceOver says the reason "
      'in words (bounded: $bounded)',
      (tester) async {
        await tester.pumpWidget(
          shellHost(
            Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 420,
                height: bounded ? 500 : null,
                child: InspectorDiffView(
                  path: 'src/main.rs',
                  diff: null,
                  error: ZanshinFfiException('jj.config_error', wideJjError),
                  layout: DiffLayoutSetting.unified,
                  onLayoutChanged: (_) {},
                ),
              ),
            ),
          ),
        );
        final Finder note = find.byKey(const ValueKey<String>('inspector-diff-note'));
        expectWideJjError(tester, note);
        expect(spokenIn(tester, note), contains(contains(wideJjErrorSpoken)));
      },
    );
  }

  for (final ZsTheme theme in ZsTheme.values) {
    testWidgets('unified on ${theme.name}: two number columns, the looks and the matrix\'s marks', (tester) async {
      final appearance = ZsAppearance(theme: theme);
      final colors = ZsColors.resolve(appearance);
      await tester.pumpWidget(view(matrix(), appearance: appearance));
      expect(paintedWordMarks(tester, colors), <String, List<String>>{
        '        .map_err(|err| {': <String>['+{'],
        '        .map_err(GitResetHeadError::from_git(err.into_error()))?;': <String>[
          '+${' ' * 8}.map_err(',
          '-(err.into_error())',
        ],
        '    child: Text(isLastStep ? s.functionWizard_savesaveLabel : s.functionWizard_next),': <String>[
          '-s.functionWizard_save',
          '+saveLabel',
        ],
        '  // Small side padding.': <String>['+// Small side padding.'],
        '  padding: Spacing.spacing8spacing2,': <String>['+  ', '-spacing8', '+spacing2'],
        '  // The phone layout on a device.': <String>['-// The', '-layout', '-device.'],
        '  testWidgets(\'shows Funktion speichern\', (tester) async {': <String>[
          '-  testWidgets(\'shows Funktion speichern',
        ],
        '  // The tablet shows the long label.': <String>['+The', '+tablet shows the long label.'],
      });

      Color fill(String text) =>
          tester
              .widget<Container>(
                find.ancestor(of: find.text(text, findRichText: true), matching: find.byType(Container)).first,
              )
              .color ??
          const Color(0x00000000);
      Color ink(String number) => tester.widget<Text>(find.text(number).first).style!.color!;

      // A changed line: no fill, both numbers in their hue, `--text` ink.
      const changed = '        .map_err(GitResetHeadError::from_git(err.into_error()))?;';
      expect(fill(changed).a, 0);
      expect(ink('2459'), colors.add);
      expect(tester.widget<Text>(find.text('2454').last).style!.color, colors.rem);
      // An added line: the green fill, its number green, the left column blank.
      expect(fill('            PathError { path, source }'), colors.addBg);
      expect(ink('2457'), colors.add);
      // A removed line of the block: the red fill, its number red.
      expect(fill('  // The phone layout on a device.'), colors.remBg);
      expect(ink('   9'), colors.rem, reason: 'four columns: the file\'s largest number is 2459');
      // A context line: its numbers in their side's dimmed hue, muted text.
      expect(ink('2453'), colors.remLnCtx);
      expect(tester.widget<Text>(find.text('        .into_inner()')).style!.color, colors.textMuted);
      // No sigil column.
      expect(find.text('−'), findsNothing);
      expect(find.text('+'), findsNothing);
    });
  }

  group('Changed words off (Story 5.14)', () {
    // The shown [text]'s glyph colours, as runs of one colour each.
    List<(String, Color)> inks(WidgetTester tester, String text) {
      final RenderParagraph paragraph = tester.renderObject(
        find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText() == text),
      );
      final Color ink = paragraph.text.style!.color!;
      final runs = <(String, Color)>[];
      for (var at = 0; at < text.length; at++) {
        final span = paragraph.text.getSpanForPosition(TextPosition(offset: at))! as TextSpan;
        final Color color = span.style?.color ?? ink;
        if (runs.isNotEmpty && runs.last.$2 == color) {
          runs.last = (runs.last.$1 + text[at], color);
        } else {
          runs.add((text[at], color));
        }
      }
      return runs;
    }

    const changed = '        .map_err(GitResetHeadError::from_git(err.into_error()))?;';
    const removed = '  // The phone layout on a device.';

    testWidgets('unified: no fill; a changed line keeps its runs in their hue, a removed line is all its ink', (
      tester,
    ) async {
      final colors = ZsColors.resolve(const ZsAppearance());
      final FileDiff diff = matrix();
      final Finder marks = find.byType(DiffWordMarks);
      await tester.pumpWidget(view(diff));
      expect(marks, findsWidgets, reason: 'on: the fills');
      await tester.pumpWidget(view(diff, wordMarks: false));
      expect(marks, findsNothing);
      expect(inks(tester, changed), <(String, Color)>[
        ('        .map_err(', colors.add),
        ('GitResetHeadError::from_git', colors.text),
        ('(err.into_error())', colors.rem),
        (')?;', colors.text),
      ]);
      expect(inks(tester, '        .map_err(|err| {'), <(String, Color)>[
        ('        .map_err(|err| ', colors.text),
        ('{', colors.add),
      ]);
      expect(inks(tester, removed), <(String, Color)>[(removed, colors.rem)]);
    });

    testWidgets('side by side: no fill; each cell is all its line ink', (tester) async {
      final colors = ZsColors.resolve(const ZsAppearance());
      await tester.pumpWidget(view(matrix(), layout: DiffLayoutSetting.sideBySide, wordMarks: false));
      expect(find.byType(DiffWordMarks), findsNothing);
      const left = '        .map_err(|err| GitResetHeadError::from_git(err.into_error()))?;';
      const right = '        .map_err(GitResetHeadError::from_git)?;';
      expect(inks(tester, left), <(String, Color)>[(left, colors.rem)]);
      expect(inks(tester, right), <(String, Color)>[(right, colors.add)]);
      expect(inks(tester, removed), <(String, Color)>[(removed, colors.rem)]);
    });

    testWidgets('side by side under a ------- term: each cell is all its ink, though it keeps the other side\'s runs', (
      tester,
    ) async {
      final colors = ZsColors.resolve(const ZsAppearance());
      final FileDiff file = _file(
        hunks: <Hunk>[
          _hunk(<HunkLine>[
            _line('#         |------- left base #1 to right'),
            _line('~   1    1|x {+b+}[-z-]'),
            _line('#         |>>>>>>> Conflict ends'),
          ]),
        ],
      );
      await tester.pumpWidget(view(file, layout: DiffLayoutSetting.sideBySide, wordMarks: false));
      expect(find.byType(DiffWordMarks), findsNothing);
      expect(inks(tester, 'x b'), <(String, Color)>[('x b', colors.rem)], reason: 'the left cell holds the added run');
      expect(inks(tester, 'x z'), <(String, Color)>[('x z', colors.add)]);
    });
  });

  testWidgets('a number column is as wide as the hunk\'s largest number', (tester) async {
    await tester.pumpWidget(
      view(
        _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[_line('    9    9|a'), _line('+      100|b')]),
          ],
        ),
      ),
    );
    expect(find.text('  9'), findsNWidgets(2));
    expect(find.text('100'), findsOneWidget);
  });

  testWidgets('side by side shows each old line once, whole, with its number; marks in both layouts', (tester) async {
    await tester.pumpWidget(view(matrix(), layout: DiffLayoutSetting.sideBySide));
    expect(find.text('        .map_err(|err| GitResetHeadError::from_git(err.into_error()))?;'), findsOneWidget);
    expect(find.text('2454'), findsNWidgets(2), reason: 'the old line once on the left, the new line on the right');
    final Finder split = find.byKey(const ValueKey<String>('inspector-diff-split'));
    expect(find.descendant(of: split, matching: find.byType(IntrinsicHeight)), findsNWidgets(8 + 3 + 2));
    expect(
      paintedWordMarks(
        tester,
        ZsColors.night,
      )['        .map_err(|err| GitResetHeadError::from_git(err.into_error()))?;'],
      <String>[
        '-(err.into_error())',
      ],
    );
  });

  testWidgets('a conflict header is a dim full-width row without numbers', (tester) async {
    for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
      await tester.pumpWidget(
        view(
          _file(
            hunks: <Hunk>[
              _hunk(<HunkLine>[_line('#         |<<<<<<< Created conflict'), _line('+        1|{+x+}')]),
            ],
          ),
          layout: layout,
        ),
      );
      final Finder header = find.text('<<<<<<< Created conflict');
      expect(tester.widget<Text>(header).style!.color, ZsColors.night.textDim);
      if (layout == DiffLayoutSetting.unified) {
        expect(
          tester.getTopLeft(header).dx,
          tester.getTopLeft(find.byType(InspectorDiffView)).dx + 1 + 10,
          reason: 'no number columns: the text starts at 10 inside the well\'s 1 px border',
        );
      }
    }
  });

  testWidgets('Story 10.43: no hunk header; a picked part keeps its checkbox on its row and its pick column', (
    tester,
  ) async {
    final Finder partCheck = find.bySemanticsIdentifier('inspector-part-check');
    final Finder hunkHeader = find.textContaining('@@');
    await tester.pumpWidget(view(matrix(), partPicked: (_) => true));
    expect(partCheck, findsNothing, reason: 'no sections');
    expect(find.byKey(const ValueKey<String>('inspector-hunk-header')), findsNothing);
    final FileDiff picked = _file(
      hunks: <Hunk>[
        Hunk(
          before: (start: 0, end: 1),
          after: (start: 0, end: 1),
          symbol: null,
          sections: const [HunkKey(oldStart: 0, oldCount: 1, newStart: 0, newCount: 1)],
          removed: 1,
          added: 1,
          lines: <HunkLine>[_line('~   1    1|[-a-]{+b+}')],
        ),
      ],
    );
    await tester.pumpWidget(view(picked, partPicked: (_) => true));
    expect(partCheck, findsOneWidget, reason: 'one part, one box');
    expect(hunkHeader, findsNothing);
    const ZsColors colors = ZsColors.night;
    final Finder pin = find.byKey(const ValueKey<String>('inspector-line-pin'));
    expect(_stripOf(tester, pin), (pick: colors.accentLine, grip: colors.accentLine.withValues(alpha: 0)));
    // The strip fills the pinned group's 10 px padding: a 2 px pick column, then the 8 px grip column.
    final Finder strip = find.byKey(const ValueKey<String>('inspector-part-grip'));
    expect(tester.getSize(strip).width, 10);
    expect(tester.getTopLeft(strip).dx, tester.getTopLeft(pin).dx);
    await tester.pumpWidget(view(picked, partPicked: (_) => true, layout: DiffLayoutSetting.sideBySide));
    expect(partCheck, findsOneWidget);
    expect(hunkHeader, findsNothing);
    // Side by side the gutter column is 32 px: the strip, then the 22 px checkbox cell.
    expect(tester.getSize(strip).width, 10);
    expect(tester.getCenter(partCheck).dx - tester.getTopLeft(strip).dx, closeTo(10 + 11, .5));
  });

  testWidgets('Hunk Grip Study: the pointer on a part lights its strip, on the strip more, with the grab cursor', (
    tester,
  ) async {
    const ZsColors colors = ZsColors.night;
    final Color accent = colors.accentLine;
    final FileDiff two = _file(
      hunks: <Hunk>[
        Hunk(
          before: (start: 0, end: 4),
          after: (start: 0, end: 4),
          symbol: null,
          sections: const [
            HunkKey(oldStart: 0, oldCount: 1, newStart: 0, newCount: 1),
            HunkKey(oldStart: 2, oldCount: 1, newStart: 2, newCount: 1),
          ],
          removed: 2,
          added: 2,
          lines: <HunkLine>[
            _line('-   1     |p1 old'),
            _line('+        1|p1 new'),
            _line('    2    2|ctx'),
            _line('-   3     |p2 old'),
            _line('+        3|p2 new'),
          ],
        ),
      ],
    );
    final dragged = <List<HunkKey>>[];
    for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await tester.pumpWidget(
        view(
          two,
          layout: layout,
          partPicked: (key) => key.oldStart == 2,
          partSource: (sections, symbol, strip) => GestureDetector(
            onTapDown: (_) => dragged.add(sections),
            child: strip,
          ),
        ),
      );
      ({Color pick, Color grip})? strip(String text) => _stripOf(tester, _rowOf(text, layout));
      final Color unlit = accent.withValues(alpha: 0);
      final Color part = accent.withValues(alpha: accent.a * .38);
      final Color grip = accent.withValues(alpha: accent.a * .66);
      expect(strip('ctx'), isNull, reason: '$layout: a context row has no strip');
      expect(strip('p1 old'), (pick: unlit, grip: unlit), reason: '$layout: at rest an unpicked part shows nothing');
      expect(strip('p2 old'), (pick: accent, grip: unlit), reason: '$layout: a picked part keeps its line');
      // The pointer on the code of a row lights its whole part.
      await mouse.moveTo(tester.getCenter(find.text('p1 new')));
      await tester.pump();
      expect(
        <Object?>[strip('p1 old'), strip('p1 new')],
        <Object?>[
          (pick: part, grip: part),
          (pick: part, grip: part),
        ],
        reason: '$layout: not picked, both columns as one grip',
      );
      await mouse.moveTo(tester.getCenter(find.text('p2 new')));
      await tester.pump();
      expect(strip('p1 old'), (pick: unlit, grip: unlit));
      expect(strip('p2 old'), (pick: accent, grip: part), reason: '$layout: picked, the grip column beside the line');
      // On the strip itself: stronger, and the grab cursor.
      final Finder grips = find.byKey(const ValueKey<String>('inspector-part-grip'));
      final Finder p2Grip = find.descendant(of: _rowOf('p2 old', layout), matching: grips);
      await mouse.moveTo(tester.getCenter(p2Grip));
      await tester.pump();
      expect(strip('p2 new'), (pick: accent, grip: grip), reason: '$layout: on the strip');
      expect(tester.widget<MouseRegion>(p2Grip).cursor, SystemMouseCursors.grab);
      // A press on the strip reaches the part's drag source; the checkbox is not one.
      await tester.tapAt(tester.getCenter(p2Grip));
      expect(dragged.last, const <HunkKey>[HunkKey(oldStart: 2, oldCount: 1, newStart: 2, newCount: 1)]);
      final int presses = dragged.length;
      await tester.tap(find.bySemanticsIdentifier('inspector-part-check').first);
      expect(dragged, hasLength(presses), reason: '$layout: the checkbox only picks');
      // Leaving the hunk clears it.
      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(strip('p2 old'), (pick: accent, grip: unlit));
      await mouse.removePointer();
    }
  });

  testWidgets('a mouse drag selects code only when it starts on the code, not on the gutter or a line number', (
    tester,
  ) async {
    final FileDiff one = _file(
      hunks: <Hunk>[
        Hunk(
          before: (start: 0, end: 2),
          after: (start: 0, end: 2),
          symbol: null,
          sections: const [HunkKey(oldStart: 0, oldCount: 1, newStart: 0, newCount: 1)],
          removed: 1,
          added: 1,
          lines: <HunkLine>[_line('-   1     |p1 old'), _line('+        1|p1 new'), _line('    2    2|ctx')],
        ),
      ],
    );
    bool selected() => tester
        .renderObjectList<RenderParagraph>(find.byType(RichText))
        .any((p) => p.selections.any((s) => !s.isCollapsed));
    Future<void> dragFrom(Offset start) async {
      final TestGesture mouse = await tester.startGesture(start, kind: PointerDeviceKind.mouse);
      for (var i = 0; i < 60; i++) {
        await mouse.moveBy(const Offset(1, 0));
        await tester.pump();
      }
      await mouse.up();
      await tester.pump();
    }

    for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
      await tester.pumpWidget(view(one, layout: layout, partPicked: (_) => false));
      final Finder row = _rowOf('ctx', layout);
      final Offset number = tester.getCenter(find.descendant(of: row, matching: find.text('2')).first);
      await dragFrom(number);
      expect(selected(), isFalse, reason: '$layout: from a line number');
      await dragFrom(tester.getCenter(find.bySemanticsIdentifier('inspector-part-check').first));
      expect(selected(), isFalse, reason: '$layout: from the gutter');
      await dragFrom(tester.getTopLeft(find.text('ctx').first) + const Offset(1, 4));
      expect(selected(), isTrue, reason: '$layout: from the code');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a mouse drag from the blank before a line\'s text across the next line selects, in both layouts', (
    tester,
  ) async {
    final FileDiff two = _file(
      hunks: <Hunk>[
        _hunk(<HunkLine>[_line('    1    1|alpha'), _line('    2    2|beta')]),
      ],
    );
    // The selected range of [text]'s first paragraph, if any.
    TextRange? selection(String text) => tester
        .renderObjectList<RenderParagraph>(find.descendant(of: find.text(text).first, matching: find.byType(RichText)))
        .expand((p) => p.selections)
        .where((s) => !s.isCollapsed)
        .firstOrNull;
    bool selects(String text) => selection(text) != null;
    Future<void> dragToBeta(Offset start) async {
      final TestGesture mouse = await tester.startGesture(start, kind: PointerDeviceKind.mouse);
      await tester.pump();
      final Offset end = tester.getCenter(find.text('beta').first);
      for (var i = 1; i <= 10; i++) {
        await mouse.moveTo(Offset.lerp(start, end, i / 10)!);
        await tester.pump();
      }
      await mouse.up();
      await tester.pump();
      await mouse.removePointer();
    }

    for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
      await tester.pumpWidget(view(two, layout: layout));
      // 4 px left of the text: in the 8 px blank after the line's number.
      await dragToBeta(tester.getTopLeft(find.text('alpha').first) + const Offset(-4, 4));
      expect(
        selection('alpha'),
        const TextRange(start: 0, end: 5),
        reason: '$layout: the whole line the drag started before',
      );
      expect(selects('beta'), isTrue, reason: '$layout: the next line');
      await tester.pumpWidget(const SizedBox.shrink());
    }
    // Unified, the blank between the old and the new number column stays with the numbers.
    await tester.pumpWidget(view(two));
    final Finder numbers = find.descendant(of: _rowOf('alpha', DiffLayoutSetting.unified), matching: find.text('1'));
    await dragToBeta(
      Offset.lerp(tester.getCenter(numbers.first), tester.getCenter(numbers.last), 0.5)!,
    );
    expect(selects('alpha') || selects('beta'), isFalse, reason: 'from between the number columns');
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('a new fill or new marks repaint the line; equal ones do not', (tester) async {
    await tester.pumpWidget(
      view(
        _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[_line('+        1|  x = {+42+};')]),
          ],
        ),
      ),
    );
    final PaintedWordMark mark = (range: const TextRange(start: 6, end: 8), color: ZsColors.night.addWordBg);
    final Color remFill = ZsColors.night.remWordBg;
    // The pumped line's own marks, set again.
    final RenderDiffWordMarks box = tester.renderObject<RenderDiffWordMarks>(find.byType(DiffWordMarks))
      ..marks = <PaintedWordMark>[mark];
    expect(box.debugNeedsPaint, isFalse, reason: 'the same marks');
    box.marks = <PaintedWordMark>[(range: mark.range, color: remFill)];
    expect(box.debugNeedsPaint, isTrue, reason: 'a new fill');
    await tester.pump();
    expect(box.debugNeedsPaint, isFalse);
    box.marks = <PaintedWordMark>[(range: const TextRange(start: 2, end: 3), color: remFill)];
    expect(box.debugNeedsPaint, isTrue, reason: 'new marks');
  });

  testWidgets('a side-by-side cell clips its text and a mark at its edge', (tester) async {
    await tester.pumpWidget(
      view(
        _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[_line('+        1|xxxxx{+${'y' * 60}+}z')]),
          ],
        ),
        layout: DiffLayoutSetting.sideBySide,
      ),
    );
    final Finder marks = find.byType(DiffWordMarks);
    final RenderParagraph paragraph = tester.renderObject(
      find.descendant(of: marks, matching: find.byType(RichText)),
    );
    final TextBox box = paragraph.getBoxesForSelection(const TextSelection(baseOffset: 5, extentOffset: 65)).single;
    // Story 10.52: the text keeps its whole width so it can scroll sideways; the cell's clip cuts it.
    final RenderBox clip = tester.renderObject(find.ancestor(of: marks, matching: find.byType(ClipRect)).first);
    final double cellRight = clip.localToGlobal(Offset(clip.size.width, 0)).dx;
    expect(paragraph.localToGlobal(Offset(box.left, 0)).dx, lessThan(cellRight));
    expect(paragraph.localToGlobal(Offset(box.right, 0)).dx, greaterThan(cellRight), reason: 'the run reaches past');
    expect(
      tester.renderObject(marks),
      paints
        ..rect(
          rect: Rect.fromLTRB(box.left, 0, box.right, paragraph.size.height),
          color: ZsColors.night.addWordBg,
        )
        ..paragraph(),
    );
  });

  testWidgets('a selection across a marked line paints over the mark; the glyphs keep their colours', (tester) async {
    // A line short enough to drag across inside the hunk's width.
    await tester.pumpWidget(
      view(
        _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[_line('+        1|  x = {+42+};')]),
          ],
        ),
      ),
    );
    final Finder marks = find.byType(DiffWordMarks);
    final RenderParagraph paragraph = tester.renderObject(find.descendant(of: marks, matching: find.byType(RichText)));
    final TextBox word = paragraph.getBoxesForSelection(const TextSelection(baseOffset: 6, extentOffset: 8)).single;
    final double middle = paragraph.size.height / 2;
    final TestGesture gesture = await tester.startGesture(
      paragraph.localToGlobal(Offset(1, middle)),
      kind: PointerDeviceKind.mouse,
    );
    addTearDown(gesture.removePointer);
    await tester.pump();
    await gesture.moveTo(paragraph.localToGlobal(Offset(paragraph.size.width - 1, middle)));
    await tester.pump();
    await gesture.up();
    await tester.pump();

    expect(
      tester.renderObject(marks),
      paints
        ..rect(rect: Rect.fromLTRB(word.left, 0, word.right, paragraph.size.height), color: ZsColors.night.addWordBg)
        ..something((method, arguments) {
          // A paint keeps its colour in 32-bit floats: compare it the way the canvas holds it.
          if (method != #drawRect || (arguments[1] as Paint).color.toARGB32() != paragraph.selectionColor!.toARGB32()) {
            return false;
          }
          final rect = arguments.first as Rect;
          return rect.left <= word.left && rect.right >= word.right;
        })
        ..paragraph(),
    );
    expect(paintedWordMarks(tester, ZsColors.night), <String, List<String>>{
      '  x = 42;': <String>['+42'],
    });
  });

  testWidgets('Story 10.43: no hunk header — no range, no symbol, no counts; hunks follow each other with a line', (
    tester,
  ) async {
    await tester.pumpWidget(
      view(
        _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[_line('-   5     |[-old-]'), _line('+        5|{+new+}')], symbol: 'fn main()'),
            _hunk(<HunkLine>[_line('    6    6|same')], before: (start: 9, end: 10)),
          ],
        ),
      ),
    );
    expect(find.text('fn main()'), findsNothing);
    expect(find.textContaining('@@'), findsNothing);
    expect(find.text('+1'), findsNothing);
    expect(find.text('−1'), findsNothing);
    expect(find.text('old'), findsOneWidget, reason: 'no trailing newline');
    expect(find.byKey(const ValueKey<String>('inspector-unchanged-text')), findsNothing, reason: 'no line count known');
  });

  /// A two-hunk file of 120 lines: hunks over left 1-8 and 16-24 (Story 10.43's matrix).
  FileDiff gapped({int leftLineCount = 120}) => FileDiff(
    path: 'src/main.rs',
    kind: FileChangeKind.modified,
    fromPath: null,
    binary: false,
    modeChange: false,
    sections: const <HunkKey>[],
    hunks: <Hunk>[
      _hunk(
        <HunkLine>[
          for (var n = 1; n <= 7; n++) _line('${'$n'.padLeft(5)} ${'$n'.padLeft(4)}|c$n'),
          _line('~   8    8|[-a-]{+b+}'),
        ],
        before: (start: 0, end: 8),
      ),
      _hunk(
        <HunkLine>[
          for (var n = 16; n <= 24; n++) _line('${'$n'.padLeft(5)} ${'$n'.padLeft(4)}|c$n'),
        ],
        before: (start: 15, end: 24),
      ),
    ],
    removed: 1,
    added: 1,
    fingerprint: 'g',
    leftLineCount: leftLineCount,
  );

  group('the code style', () {
    TextStyle code({String? font, int size = 11}) =>
        codeTextStyle(GeneralSettings(codeFont: font, codeSize: size), font == null ? null : <String>[font]);

    // A line number, padded to the file's digits.
    final Finder number24 = find.byWidgetPredicate((w) => w is Text && w.data?.trim() == '24').first;

    double numberColumn(WidgetTester tester) =>
        tester.getSize(find.ancestor(of: number24, matching: find.byType(SizedBox)).first).width;

    for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
      testWidgets('$layout: size 14 draws the lines at 14 and widens the number column; the gap rows keep theirs', (
        tester,
      ) async {
        final FileDiff diff = gapped();
        await tester.pumpWidget(view(diff, layout: layout, codeStyle: code()));
        final double narrow = numberColumn(tester);
        await tester.pumpWidget(view(diff, layout: layout, codeStyle: code(size: 14)));
        expect(tester.widget<Text>(find.text('c1').first).style!.fontSize, 14);
        expect(tester.widget<Text>(number24).style!.fontSize, 14);
        expect(numberColumn(tester), greaterThan(narrow));
        expect(tester.widget<Text>(find.text('7 unchanged lines')).style!.fontSize, 11.5, reason: 'a gap row');
      });
    }

    testWidgets('Menlo reaches the line text, the numbers and the no-newline marker', (tester) async {
      final FileDiff diff = _file(
        hunks: <Hunk>[
          _hunk(<HunkLine>[_line('    1    1|x'), _line('+        2|{+end+}', newline: false)]),
        ],
      );
      for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
        await tester.pumpWidget(
          view(
            diff,
            layout: layout,
            codeStyle: code(font: 'Menlo'),
          ),
        );
        for (final String text in ['x', '1', noNewlineMarker]) {
          final TextStyle style = tester.widget<Text>(find.text(text).first).style!;
          expect(style.fontFamily, 'Menlo', reason: '$layout $text');
          expect(style.fontFamilyFallback, [ZsType.monoFamily, ZsType.sansFamily], reason: '$layout $text');
        }
      }
    });
  });

  group('Story 10.43: unchanged gap rows', () {
    /// The view of [diff] [width] wide with [read] as its gap read, the reads in [reads]; inside a reveal scope when
    /// [scoped].
    Widget gapView(
      FileDiff diff, {
      HunkLinesRead? read,
      DiffLayoutSetting layout = DiffLayoutSetting.unified,
      bool scoped = false,
      Object? linesRevision,
      DiffLineMenu? lineMenu,
      double width = 520,
      bool scrollTogether = true,
    }) {
      final Widget view = InspectorDiffView(
        path: 'src/main.rs',
        diff: diff,
        error: null,
        layout: layout,
        onLayoutChanged: (_) {},
        readLines: read,
        linesRevision: linesRevision,
        lineMenu: lineMenu,
        scrollTogether: scrollTogether,
      );
      // The host's overlay sizes its child tightly to the window: the Align lets the view be [width] wide.
      return shellHost(
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: scoped ? InspectorCheckReveal(child: view) : view,
          ),
        ),
      );
    }

    /// The read of lines [start] + 1 to [end] as the worker returns it: none past the file's [fileEnd].
    List<HunkLine> lines(int start, int end, {int? fileEnd}) => <HunkLine>[
      for (var n = start + 1; n <= math.min(end, fileEnd ?? end); n++)
        _line('${'$n'.padLeft(5)} ${'$n'.padLeft(4)}|u$n'),
    ];

    /// Two one-line hunks at lines 1 and 33 of 33: one gap of 31 between them.
    FileDiff twoEnds() => FileDiff(
      path: 'src/main.rs',
      kind: FileChangeKind.modified,
      fromPath: null,
      binary: false,
      modeChange: false,
      sections: const <HunkKey>[],
      hunks: <Hunk>[
        _hunk(<HunkLine>[_line('~   1    1|[-a-]{+b+}')], before: (start: 0, end: 1)),
        _hunk(<HunkLine>[_line('~  33   33|[-a-]{+b+}')], before: (start: 32, end: 33)),
      ],
      removed: 2,
      added: 2,
      fingerprint: 'g',
      leftLineCount: 33,
    );

    const conflictHeader = '<<<<<<< conflict';

    /// Hunks over left 1-8 (7 lines of 200 characters, a [conflictHeader]) and 16-24 of 120: gaps of 7 and 96.
    FileDiff longGaps() => FileDiff(
      path: 'src/main.rs',
      kind: FileChangeKind.modified,
      fromPath: null,
      binary: false,
      modeChange: false,
      sections: const <HunkKey>[],
      hunks: <Hunk>[
        _hunk(
          <HunkLine>[
            for (var n = 1; n <= 7; n++) _line('${'$n'.padLeft(5)} ${'$n'.padLeft(4)}|c$n ${'x' * 200}'),
            _line('#         |$conflictHeader'),
            _line('~   8    8|[-a-]{+b+}'),
          ],
          before: (start: 0, end: 8),
        ),
        _hunk(
          <HunkLine>[
            for (var n = 16; n <= 24; n++) _line('${'$n'.padLeft(5)} ${'$n'.padLeft(4)}|c$n'),
          ],
          before: (start: 15, end: 24),
        ),
      ],
      removed: 1,
      added: 1,
      fingerprint: 'g',
      leftLineCount: 120,
    );

    testWidgets('side by side, a right-click on either half of a line a gap opened gives the menu its number', (
      tester,
    ) async {
      final menuLines = <int>[];
      await tester.pumpWidget(
        gapView(
          twoEnds(),
          read: (s, e) async => lines(s, e),
          layout: DiffLayoutSetting.sideBySide,
          lineMenu: (context, line) {
            menuLines.add(line);
            return const <ZsMenuEntry>[ZsMenuItem(label: 'Line row')];
          },
        ),
      );
      await tester.tap(find.bySemanticsIdentifier('inspector-unchanged-down'));
      await tester.pumpAndSettle();
      final Finder u5 = find.text('u5');
      expect(u5, findsNWidgets(2), reason: 'left and right');
      for (final half in <Finder>[u5.first, u5.last]) {
        await tester.tap(half, buttons: kSecondaryButton);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
      expect(menuLines, <int>[5, 5]);
    });

    testWidgets('an empty gap read leaves the gap closed with its count; the next click reads again', (tester) async {
      final reads = <(int, int)>[];
      await tester.pumpWidget(
        gapView(
          twoEnds(),
          read: (s, e) async {
            reads.add((s, e));
            return const <HunkLine>[];
          },
        ),
      );
      await tester.tap(find.bySemanticsIdentifier('inspector-unchanged-down'));
      await tester.pumpAndSettle();
      expect(find.text('31 unchanged lines'), findsOneWidget, reason: 'still closed, its count unchanged');
      await tester.tap(find.bySemanticsIdentifier('inspector-unchanged-down'));
      await tester.pumpAndSettle();
      expect(reads, <(int, int)>[(1, 32), (1, 32)], reason: 'nothing was kept: the next click reads again');
    });

    testWidgets('a gap read that stops short shows the lines it got; the count drops by exactly that many', (
      tester,
    ) async {
      // The file ends at line 11 now: the read of lines 2 to 32 returns lines 2 to 11.
      await tester.pumpWidget(gapView(twoEnds(), read: (s, e) async => lines(s, e, fileEnd: 11)));
      await tester.tap(find.bySemanticsIdentifier('inspector-unchanged-down'));
      await tester.pumpAndSettle();
      expect(find.text('u2'), findsOneWidget);
      expect(find.text('u11'), findsOneWidget);
      expect(find.text('21 unchanged lines'), findsOneWidget, reason: '31 less the 10 lines shown');
    });

    testWidgets('two hunks: 7 lines between, 96 at the bottom, no top gap; ↕ on 7, ↓ and Show all on 96', (
      tester,
    ) async {
      for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
        await tester.pumpWidget(gapView(gapped(), read: (s, e) async => lines(s, e), layout: layout));
        expect(find.text('7 unchanged lines'), findsOneWidget, reason: '$layout');
        expect(find.text('96 unchanged lines'), findsOneWidget);
        expect(find.bySemanticsIdentifier('inspector-unchanged-show'), findsOneWidget, reason: 'the 7: one ↕');
        expect(find.bySemanticsIdentifier('inspector-unchanged-down'), findsOneWidget, reason: 'the 96: ↓');
        expect(find.bySemanticsIdentifier('inspector-unchanged-up'), findsNothing, reason: 'not on the bottom gap');
        expect(find.bySemanticsIdentifier('inspector-unchanged-all'), findsOneWidget);
        expect(find.bySemanticsLabel('Show 7 lines'), findsOneWidget);
        expect(find.bySemanticsLabel('Show 20 lines below'), findsOneWidget);
      }
    });

    testWidgets('scrolled sideways by 100, a gap row\'s text and Show all keep their place in both layouts, and a '
        'conflict header\'s text moves inside its padding (both layouts)', (tester) async {
      final FileDiff gaps = longGaps();
      final Finder unchanged = find.byKey(const ValueKey<String>('inspector-unchanged-text'));
      final Finder all = find.bySemanticsIdentifier('inspector-unchanged-all');
      for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
        await tester.pumpWidget(gapView(gaps, read: (s, e) async => lines(s, e), layout: layout));
        expect(unchanged, findsNWidgets(2), reason: '$layout');
        expect(all, findsOneWidget, reason: '$layout');
        List<Rect> places() => <Rect>[
          tester.getRect(unchanged.first),
          tester.getRect(unchanged.last),
          tester.getRect(all),
        ];
        final List<Rect> before = places();
        final ScrollController horizontal = tester
            .widget<ZsScrollArea>(find.byType(ZsScrollArea))
            .horizontalController!;
        expect(horizontal.position.maxScrollExtent, greaterThan(100), reason: '$layout');
        horizontal.jumpTo(100);
        await tester.pump();
        expect(places(), before, reason: '$layout: gap rows stay');
        final Finder text = find.text(conflictHeader);
        final double rowLeft = tester.getRect(find.ancestor(of: text, matching: find.byType(DiffTextLead)).first).left;
        final Rect clip = tester.getRect(find.ancestor(of: text, matching: find.byType(ClipRect)).first);
        expect(
          clip.left - rowLeft,
          layout == DiffLayoutSetting.unified ? 10 : 8,
          reason: '$layout: the header\'s padding',
        );
        expect(tester.getTopLeft(text).dx, closeTo(clip.left - 100, .01), reason: '$layout: the header\'s text moves');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets(
      'in a band narrower than its content, ↓ and Show all lie inside the body and Show all opens the gap; the text '
      'ends in an ellipsis and keeps its full text for VoiceOver (every layout, the sides together and apart)',
      (tester) async {
        final Finder text = find.text('96 unchanged lines');
        final Finder down = find.bySemanticsIdentifier('inspector-unchanged-down');
        final Finder all = find.bySemanticsIdentifier('inspector-unchanged-all');
        for (final (DiffLayoutSetting layout, bool together) in const <(DiffLayoutSetting, bool)>[
          (DiffLayoutSetting.unified, true),
          (DiffLayoutSetting.sideBySide, true),
          (DiffLayoutSetting.sideBySide, false),
        ]) {
          final what = '$layout, together: $together';
          // The test font's glyphs are square, about twice as wide as the app's: 300 here is about the Undo
          // Timeline's narrowest 216.
          await tester.pumpWidget(
            gapView(
              gapped(),
              read: (s, e) async => lines(s, e),
              layout: layout,
              width: 300,
              scrollTogether: together,
            ),
          );
          final Rect body = tester.getRect(find.byType(ZsScrollArea));
          expect(body.expandToInclude(tester.getRect(down)), body, reason: '$what: ↓ lies inside the body');
          expect(body.expandToInclude(tester.getRect(all)), body, reason: '$what: Show all lies inside the body');
          final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(text);
          expect(
            paragraph.size.width,
            lessThan(paragraph.getMaxIntrinsicWidth(double.infinity)),
            reason: '$what: the text is cut',
          );
          expect(tester.widget<Text>(text).overflow, TextOverflow.ellipsis, reason: '$what: with an ellipsis');
          expect(find.bySemanticsLabel('96 unchanged lines'), findsOneWidget, reason: '$what: its full text');
          await tester.tap(all);
          await tester.pumpAndSettle();
          expect(text, findsNothing, reason: '$what: Show all opened the gap');
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
    );

    testWidgets(
      'sides apart, a wheel over a band\'s right half scrolls only the right side, over its left half only the left '
      'side; the band\'s text and Show all stay',
      (tester) async {
        await tester.pumpWidget(
          gapView(
            longGaps(),
            read: (s, e) async => lines(s, e),
            layout: DiffLayoutSetting.sideBySide,
            scrollTogether: false,
          ),
        );
        final ZsScrollArea area = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea));
        final ScrollController left = area.horizontalController!;
        final ScrollController right = area.trailingHorizontalController!;
        final Finder text = find.text('96 unchanged lines');
        final Finder all = find.bySemanticsIdentifier('inspector-unchanged-all');
        (Rect, Rect) band() => (tester.getRect(text), tester.getRect(all));
        final (Rect, Rect) home = band();
        final Rect body = tester.getRect(find.byType(ZsScrollArea));
        var pointers = 1;
        Future<void> wheelAt(double share) async {
          final pointer = TestPointer(pointers++, PointerDeviceKind.mouse);
          await tester.sendEventToBinding(
            pointer.hover(Offset(body.left + body.width * share, tester.getCenter(text).dy)),
          );
          await tester.sendEventToBinding(pointer.scroll(const Offset(30, 0)));
          await tester.pump();
        }

        await wheelAt(.75);
        expect(right.offset, greaterThan(0), reason: 'right half: the right side scrolls');
        expect(left.offset, 0, reason: 'right half: the left side stays');
        expect(band(), home, reason: 'right half: the band stays');
        final double rightOffset = right.offset;
        await wheelAt(.25);
        expect(left.offset, greaterThan(0), reason: 'left half: the left side scrolls');
        expect(right.offset, rightOffset, reason: 'left half: the right side stays');
        expect(band(), home, reason: 'left half: the band stays');
      },
    );

    testWidgets(
      'unified and side by side with the sides together, a wheel over a band scrolls the one horizontal scroll; the '
      'band\'s text and Show all stay',
      (tester) async {
        final Finder text = find.text('96 unchanged lines');
        final Finder all = find.bySemanticsIdentifier('inspector-unchanged-all');
        (Rect, Rect) band() => (tester.getRect(text), tester.getRect(all));
        var pointers = 1;
        for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
          await tester.pumpWidget(gapView(longGaps(), read: (s, e) async => lines(s, e), layout: layout));
          final ScrollController horizontal = tester
              .widget<ZsScrollArea>(find.byType(ZsScrollArea))
              .horizontalController!;
          final (Rect, Rect) home = band();
          final pointer = TestPointer(pointers++, PointerDeviceKind.mouse);
          await tester.sendEventToBinding(
            pointer.hover(Offset(tester.getCenter(find.byType(ZsScrollArea)).dx, tester.getCenter(text).dy)),
          );
          await tester.sendEventToBinding(pointer.scroll(const Offset(30, 0)));
          await tester.pump();
          expect(horizontal.offset, greaterThan(0), reason: '$layout: the scroll moves');
          expect(band(), home, reason: '$layout: the band stays');
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
    );

    testWidgets('a band wider than a narrow body adds nothing to the sideways extent (every layout, the sides together '
        'and apart)', (tester) async {
      for (final (DiffLayoutSetting layout, bool together) in const <(DiffLayoutSetting, bool)>[
        (DiffLayoutSetting.unified, true),
        (DiffLayoutSetting.sideBySide, true),
        (DiffLayoutSetting.sideBySide, false),
      ]) {
        final what = '$layout, together: $together';
        // Every code line fits in 300; the 96-line band's text is cut.
        await tester.pumpWidget(
          gapView(gapped(), read: (s, e) async => lines(s, e), layout: layout, width: 300, scrollTogether: together),
        );
        final ZsScrollArea area = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea));
        expect(area.horizontalController!.position.maxScrollExtent, 0, reason: '$what: nothing to scroll');
        expect(
          area.trailingHorizontalController?.position.maxScrollExtent,
          together ? null : 0,
          reason: '$what: nothing to scroll on the right',
        );
        final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(find.text('96 unchanged lines'));
        expect(
          paragraph.size.width,
          lessThan(paragraph.getMaxIntrinsicWidth(double.infinity)),
          reason: '$what: the band is wider than the body',
        );
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('↓ on 31 opens 20 below the hunk above; ↑ 20 above the hunk below; one read per gap', (tester) async {
      final reads = <(int, int)>[];
      final diff = FileDiff(
        path: 'src/main.rs',
        kind: FileChangeKind.modified,
        fromPath: null,
        binary: false,
        modeChange: false,
        sections: const <HunkKey>[],
        hunks: <Hunk>[
          _hunk(<HunkLine>[_line('~   1    1|[-a-]{+b+}')], before: (start: 0, end: 1)),
          _hunk(<HunkLine>[_line('~  33   33|[-a-]{+b+}')], before: (start: 32, end: 33)),
        ],
        removed: 2,
        added: 2,
        fingerprint: 'g',
        leftLineCount: 33,
      );
      await tester.pumpWidget(
        gapView(
          diff,
          read: (s, e) async {
            reads.add((s, e));
            return lines(s, e);
          },
        ),
      );
      expect(find.text('31 unchanged lines'), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('inspector-unchanged-down'));
      await tester.pumpAndSettle();
      expect(reads, <(int, int)>[(1, 32)], reason: "the gap's whole range, once");
      expect(find.text('11 unchanged lines'), findsOneWidget);
      expect(find.text('u2'), findsOneWidget);
      expect(find.text('u21'), findsOneWidget);
      expect(find.text('u22'), findsNothing);
      expect(
        tester.getTopLeft(find.text('u21')).dy,
        lessThan(tester.getTopLeft(find.text('11 unchanged lines')).dy),
        reason: 'below the row above, above the gap row',
      );
      expect(find.bySemanticsIdentifier('inspector-unchanged-show'), findsOneWidget, reason: '11 ≤ 20: one ↕');
      await tester.tap(find.bySemanticsIdentifier('inspector-unchanged-show'));
      await tester.pumpAndSettle();
      expect(reads, hasLength(1), reason: 'cached');
      expect(find.byKey(const ValueKey<String>('inspector-unchanged-text')), findsNothing, reason: 'joined');
      expect(find.text('u32'), findsOneWidget);
    });

    testWidgets('Show all opens a gap whole; a top gap offers ↑ and Show all, not ↓', (tester) async {
      final diff = FileDiff(
        path: 'src/main.rs',
        kind: FileChangeKind.modified,
        fromPath: null,
        binary: false,
        modeChange: false,
        sections: const <HunkKey>[],
        hunks: <Hunk>[
          _hunk(<HunkLine>[_line('~  41   41|[-a-]{+b+}')], before: (start: 40, end: 41)),
        ],
        removed: 1,
        added: 1,
        fingerprint: 'g',
        leftLineCount: 81,
      );
      final Finder fortyLines = find.text('40 unchanged lines');
      await tester.pumpWidget(gapView(diff, read: (s, e) async => lines(s, e)));
      expect(fortyLines, findsNWidgets(2), reason: 'top and bottom');
      expect(find.bySemanticsIdentifier('inspector-unchanged-up'), findsOneWidget, reason: 'the top gap');
      expect(find.bySemanticsIdentifier('inspector-unchanged-down'), findsOneWidget, reason: 'the bottom gap');
      expect(
        tester.getTopLeft(find.bySemanticsIdentifier('inspector-unchanged-up')).dy,
        lessThan(tester.getTopLeft(find.text('ab')).dy),
      );
      await tester.tap(find.bySemanticsIdentifier('inspector-unchanged-all').first);
      await tester.pumpAndSettle();
      expect(fortyLines, findsOneWidget, reason: 'the top gap opened whole');
      expect(find.text('u1'), findsOneWidget);
      expect(find.text('u40'), findsOneWidget);
    });

    testWidgets('a refused read leaves the gap closed; a new diff (another fingerprint) closes every gap', (
      tester,
    ) async {
      final FileDiff diff = gapped();
      final Finder show = find.bySemanticsIdentifier('inspector-unchanged-show');
      final Finder sevenLines = find.text('7 unchanged lines');
      await tester.pumpWidget(
        gapView(diff, read: (s, e) async => throw const ZanshinFfiException('jj.jj_lib_error')),
      );
      await tester.tap(show);
      await tester.pumpAndSettle();
      expect(sevenLines, findsOneWidget, reason: 'still closed');

      await tester.pumpWidget(gapView(diff, read: (s, e) async => lines(s, e)));
      await tester.tap(show);
      await tester.pumpAndSettle();
      expect(sevenLines, findsNothing);
      final reloaded = FileDiff(
        path: 'src/main.rs',
        kind: FileChangeKind.modified,
        fromPath: null,
        binary: false,
        modeChange: false,
        sections: const <HunkKey>[],
        hunks: gapped().hunks,
        removed: 1,
        added: 1,
        fingerprint: 'another',
        leftLineCount: 120,
      );
      await tester.pumpWidget(gapView(reloaded, read: (s, e) async => lines(s, e)));
      expect(sevenLines, findsOneWidget, reason: 'the diff changed: closed again');
    });

    testWidgets('a closed handle leaves the gap closed, its re-read closes it; the controls stay live', (tester) async {
      Object? failure = RepoHandleClosedError();
      Future<List<HunkLine>> read(int s, int e) async => failure == null ? lines(s, e) : throw failure;
      final Finder show = find.bySemanticsIdentifier('inspector-unchanged-show');
      final Finder sevenLines = find.text('7 unchanged lines');
      await tester.pumpWidget(gapView(gapped(), read: read, linesRevision: 'c'));
      await tester.tap(show);
      await tester.pumpAndSettle();
      expect(sevenLines, findsOneWidget, reason: 'still closed');

      failure = null;
      await tester.tap(show);
      await tester.pumpAndSettle();
      expect(sevenLines, findsNothing, reason: 'a retry reads again');

      failure = RepoHandleClosedError();
      await tester.pumpWidget(gapView(gapped(), read: read, linesRevision: 'd'));
      await tester.pumpAndSettle();
      expect(sevenLines, findsOneWidget, reason: 'the refused re-read closed it');
    });

    testWidgets('switching the file or the whitespace mode closes every gap', (tester) async {
      Widget view(String path, DiffWhitespaceSetting whitespace) => shellHost(
        SizedBox(
          width: 520,
          child: InspectorDiffView(
            path: path,
            diff: gapped(),
            error: null,
            layout: DiffLayoutSetting.unified,
            onLayoutChanged: (_) {},
            whitespace: whitespace,
            ignoring: whitespace == DiffWhitespaceSetting.showAll ? null : gapped(),
            readLines: (s, e) async => lines(s, e),
          ),
        ),
      );
      Future<void> open() async {
        await tester.tap(find.bySemanticsIdentifier('inspector-unchanged-show'));
        await tester.pumpAndSettle();
        expect(find.text('7 unchanged lines'), findsNothing, reason: 'opened');
      }

      final Finder sevenLines = find.text('7 unchanged lines');
      await tester.pumpWidget(view('src/main.rs', DiffWhitespaceSetting.showAll));
      await open();
      await tester.pumpWidget(view('src/other.rs', DiffWhitespaceSetting.showAll));
      expect(sevenLines, findsOneWidget, reason: 'another file: closed again');
      await open();
      await tester.pumpWidget(view('src/other.rs', DiffWhitespaceSetting.ignoreAll));
      await tester.pumpAndSettle();
      expect(sevenLines, findsOneWidget, reason: 'another whitespace mode: closed again');
    });

    testWidgets('a read in flight: a second tap sends no second read; a new diff before it lands keeps the gap '
        'closed; a refusal then a retry reads again', (tester) async {
      final reads = <Completer<List<HunkLine>>>[];
      Future<List<HunkLine>> read(int start, int end) {
        final completer = Completer<List<HunkLine>>();
        reads.add(completer);
        return completer.future;
      }

      final Finder show = find.bySemanticsIdentifier('inspector-unchanged-show');
      final Finder sevenLines = find.text('7 unchanged lines');
      final Finder line9 = find.text('u9');
      final List<HunkLine> gapLines = lines(8, 15);
      await tester.pumpWidget(gapView(gapped(), read: read));
      await tester.tap(show);
      await tester.pump();
      await tester.tap(show);
      await tester.pump();
      expect(reads, hasLength(1), reason: 'the controls are inert while the read runs');

      // The diff reloads with another fingerprint before the read lands: its lines must not show.
      final reloaded = FileDiff(
        path: 'src/main.rs',
        kind: FileChangeKind.modified,
        fromPath: null,
        binary: false,
        modeChange: false,
        sections: const <HunkKey>[],
        hunks: gapped().hunks,
        removed: 1,
        added: 1,
        fingerprint: 'another',
        leftLineCount: 120,
      );
      await tester.pumpWidget(gapView(reloaded, read: read));
      reads.single.complete(gapLines);
      await tester.pumpAndSettle();
      expect(sevenLines, findsOneWidget, reason: 'still closed');
      expect(line9, findsNothing, reason: 'no stale lines');

      // A refusal leaves it closed and the controls live: a retry reads again.
      await tester.tap(show);
      await tester.pump();
      reads.last.completeError(const ZanshinFfiException('jj.jj_lib_error'));
      await tester.pumpAndSettle();
      expect(sevenLines, findsOneWidget);
      await tester.tap(show);
      await tester.pump();
      expect(reads, hasLength(3), reason: 'the retry reads again');
      reads.last.complete(gapLines);
      await tester.pumpAndSettle();
      expect(sevenLines, findsNothing);
      expect(line9, findsOneWidget);
    });

    testWidgets('a re-read in flight after a new lines revision: inert controls; a new diff before it lands closes '
        'the gap', (tester) async {
      final reads = <Completer<List<HunkLine>>>[];
      Future<List<HunkLine>> read(int start, int end) {
        final completer = Completer<List<HunkLine>>();
        reads.add(completer);
        return completer.future;
      }

      final FileDiff diff = gapped();
      final Finder down = find.bySemanticsIdentifier('inspector-unchanged-down');
      final Finder line25 = find.text('u25');
      final List<HunkLine> bottomLines = lines(24, 120);
      final Matcher twoReads = hasLength(2);
      await tester.pumpWidget(gapView(diff, read: read, linesRevision: 'c'));
      await tester.tap(down);
      await tester.pump();
      reads.single.complete(bottomLines);
      await tester.pumpAndSettle();
      expect(find.text('76 unchanged lines'), findsOneWidget, reason: '20 of the bottom 96 open');
      expect(line25, findsOneWidget);

      // Same diff at another revision: the open gap reads again, its old lines show meanwhile.
      await tester.pumpWidget(gapView(diff, read: read, linesRevision: 'd'));
      expect(reads, twoReads, reason: 'the re-read');
      expect(line25, findsOneWidget, reason: 'the old lines stay while it runs');
      await tester.tap(down);
      await tester.pump();
      expect(reads, twoReads, reason: 'the controls are inert while the re-read runs');

      // The diff reloads with another fingerprint before the re-read lands: its lines must not show.
      final reloaded = FileDiff(
        path: 'src/main.rs',
        kind: FileChangeKind.modified,
        fromPath: null,
        binary: false,
        modeChange: false,
        sections: const <HunkKey>[],
        hunks: gapped().hunks,
        removed: 1,
        added: 1,
        fingerprint: 'another',
        leftLineCount: 120,
      );
      await tester.pumpWidget(gapView(reloaded, read: read, linesRevision: 'd'));
      reads.last.complete(bottomLines);
      await tester.pumpAndSettle();
      expect(find.text('96 unchanged lines'), findsOneWidget, reason: 'closed');
      expect(line25, findsNothing, reason: 'no stale lines');
    });

    testWidgets('↑ on a gap of more than 20 opens its last 20 lines above the hunk below', (tester) async {
      // A gap of 31 between line 1 and line 33.
      final diff = FileDiff(
        path: 'src/main.rs',
        kind: FileChangeKind.modified,
        fromPath: null,
        binary: false,
        modeChange: false,
        sections: const <HunkKey>[],
        hunks: <Hunk>[
          _hunk(<HunkLine>[_line('~   1    1|[-a-]{+b+}')], before: (start: 0, end: 1)),
          _hunk(<HunkLine>[_line('~  33   33|[-c-]{+d+}')], before: (start: 32, end: 33)),
        ],
        removed: 2,
        added: 2,
        fingerprint: 'up',
        leftLineCount: 33,
      );
      await tester.pumpWidget(gapView(diff, read: (s, e) async => lines(s, e)));
      await tester.tap(find.bySemanticsIdentifier('inspector-unchanged-up'));
      await tester.pumpAndSettle();
      expect(find.text('11 unchanged lines'), findsOneWidget);
      expect(find.text('u13'), findsOneWidget, reason: 'the first of the last 20 (lines 13-32)');
      expect(find.text('u32'), findsOneWidget);
      expect(find.text('u12'), findsNothing);
      expect(
        tester.getTopLeft(find.text('11 unchanged lines')).dy,
        lessThan(tester.getTopLeft(find.text('u13')).dy),
        reason: 'the opened lines sit below the gap row',
      );
      expect(tester.getTopLeft(find.text('u32')).dy, lessThan(tester.getTopLeft(find.text('cd')).dy));
    });

    testWidgets('the number columns are as wide as the last line the gaps can open: three digits for 120', (
      tester,
    ) async {
      final Matcher bothSides = findsNWidgets(2);
      await tester.pumpWidget(gapView(gapped(), read: (s, e) async => lines(s, e)));
      expect(find.text('  1'), bothSides, reason: 'line 1 padded to three digits on both sides');
      await tester.tap(find.bySemanticsIdentifier('inspector-unchanged-all'));
      await tester.pumpAndSettle();
      expect(find.text('120'), bothSides);
    });

    testWidgets('side by side: ↕ on the 7-line gap opens its lines in both cells', (tester) async {
      await tester.pumpWidget(
        gapView(gapped(), read: (s, e) async => lines(s, e), layout: DiffLayoutSetting.sideBySide),
      );
      await tester.tap(find.bySemanticsIdentifier('inspector-unchanged-show'));
      await tester.pumpAndSettle();
      expect(find.text('7 unchanged lines'), findsNothing);
      final Matcher bothCells = findsNWidgets(2);
      expect(find.text('u9'), bothCells, reason: 'the left and the right cell');
      expect(find.text('u15'), bothCells);
    });

    testWidgets("a whitespace gap row's Show shows only while the pointer is in the code pane", (tester) async {
      await tester.pumpWidget(
        shellHost(
          SizedBox(
            width: 520,
            child: InspectorCheckReveal(
              child: InspectorDiffView(
                path: 'src/main.rs',
                diff: _textFieldFile(),
                error: null,
                layout: DiffLayoutSetting.unified,
                onLayoutChanged: (_) {},
                whitespace: DiffWhitespaceSetting.ignoreAll,
                ignoring: _textFieldIgnoring(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      double opacity() => tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: find.bySemanticsIdentifier('inspector-gap-show'),
                  matching: find.byKey(const ValueKey<String>('inspector-gap-control')),
                )
                .first,
          )
          .opacity;
      expect(find.text('21 more lines with only whitespace changes'), findsOneWidget, reason: 'the text always shows');
      final double opacityBefore = opacity();
      expect(opacityBefore, 0);
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(find.text('21 more lines with only whitespace changes')));
      await tester.pumpAndSettle();
      final double opacityInside = opacity();
      expect(opacityInside, 1);
      await mouse.removePointer();
      await tester.pumpAndSettle();
      final double opacityAfterLeave = opacity();
      expect(opacityAfterLeave, 0);
    });

    testWidgets('a reload with the same fingerprint but moved hunks closes every gap', (tester) async {
      await tester.pumpWidget(gapView(gapped(), read: (s, e) async => lines(s, e)));
      await tester.tap(find.bySemanticsIdentifier('inspector-unchanged-show'));
      await tester.pumpAndSettle();
      expect(find.text('7 unchanged lines'), findsNothing);
      final FileDiff exact = gapped();
      final shifted = FileDiff(
        path: exact.path,
        kind: exact.kind,
        fromPath: null,
        binary: false,
        modeChange: false,
        sections: const <HunkKey>[],
        hunks: <Hunk>[
          exact.hunks.first,
          _hunk(
            <HunkLine>[
              for (var n = 18; n <= 26; n++) _line('${'$n'.padLeft(5)} ${'$n'.padLeft(4)}|c$n'),
            ],
            before: (start: 17, end: 26),
          ),
        ],
        removed: exact.removed,
        added: exact.added,
        fingerprint: exact.fingerprint,
        leftLineCount: 120,
      );
      await tester.pumpWidget(gapView(shifted, read: (s, e) async => lines(s, e)));
      expect(
        find.text('9 unchanged lines'),
        findsOneWidget,
        reason: 'the moved gap is closed, not read from the cache',
      );
      expect(find.text('u9'), findsNothing);
    });

    testWidgets('without readLines a gap row shows its count only', (tester) async {
      await tester.pumpWidget(gapView(gapped()));
      expect(find.text('7 unchanged lines'), findsOneWidget);
      expect(find.bySemanticsIdentifier('inspector-unchanged-show'), findsNothing);
      expect(find.bySemanticsIdentifier('inspector-unchanged-all'), findsNothing);
    });

    testWidgets('the pointer outside the code pane hides the controls, inside shows them; counts always show', (
      tester,
    ) async {
      await tester.pumpWidget(gapView(gapped(), read: (s, e) async => lines(s, e), scoped: true));
      await tester.pumpAndSettle();
      double opacity(String identifier) => tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: find.bySemanticsIdentifier(identifier),
                  matching: find.byKey(const ValueKey<String>('inspector-gap-control')),
                )
                .first,
          )
          .opacity;
      expect(find.text('7 unchanged lines'), findsOneWidget);
      final double showOutside = opacity('inspector-unchanged-show');
      expect(showOutside, 0);
      final double allOutside = opacity('inspector-unchanged-all');
      expect(allOutside, 0);
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(find.text('c3')));
      await tester.pumpAndSettle();
      final double showInside = opacity('inspector-unchanged-show');
      expect(showInside, 1);
      final double allInside = opacity('inspector-unchanged-all');
      expect(allInside, 1);
      // The pointer leaves.
      await mouse.removePointer();
      await tester.pumpAndSettle();
      final double showAfterLeave = opacity('inspector-unchanged-show');
      expect(showAfterLeave, 0);
    });
  });

  testWidgets('a unified line wider than the hunk scrolls in a ZsScrollArea; short lines leave nothing to scroll', (
    tester,
  ) async {
    double extent() =>
        tester.widget<ZsScrollArea>(find.byType(ZsScrollArea)).horizontalController!.position.maxScrollExtent;
    await tester.pumpWidget(
      view(
        _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[
              _line('+        1|{+let message = "a line long enough to leave the inspector on its right edge";+}'),
            ]),
          ],
        ),
      ),
    );
    final double longExtent = extent();
    expect(longExtent, greaterThan(0));

    await tester.pumpWidget(
      view(
        _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[_line('+        1|{+short+}')]),
          ],
        ),
      ),
    );
    final double shortExtent = extent();
    expect(shortExtent, 0);
  });

  for (final bounded in <bool>[true, false]) {
    for (final (DiffLayoutSetting layout, bool together, String name) in const <(DiffLayoutSetting, bool, String)>[
      (DiffLayoutSetting.unified, true, 'unified'),
      (DiffLayoutSetting.sideBySide, true, 'side by side, the sides together'),
      (DiffLayoutSetting.sideBySide, false, 'side by side, the sides apart'),
    ]) {
      testWidgets(
        '$name, ${bounded ? 'bounded' : 'unbounded'}: at the end of a diff that scrolls sideways the last row '
        'ends above the bottom scroll bar\'s gutter',
        (tester) async {
          await tester.pumpWidget(
            _ZoomedDiff(
              diff: _file(
                hunks: <Hunk>[
                  _hunk(<HunkLine>[
                    for (var i = 1; i <= 40; i++) _line('+${'$i'.padLeft(9)}|{+line $i ${'.' * 120}+}'),
                  ]),
                ],
              ),
              layout: layout,
              bounded: bounded,
              scrollTogether: together,
            ),
          );
          final Finder areaFinder = find.byType(ZsScrollArea);
          final ZsScrollArea area = tester.widget(areaFinder);
          final ScrollController sideways = area.trailingHorizontalController ?? area.horizontalController!;
          expect(sideways.position.maxScrollExtent, greaterThan(0), reason: 'the bar shows');
          if (bounded) {
            final ScrollController vertical = area.controller!;
            expect(vertical.position.maxScrollExtent, greaterThan(0));
            vertical.jumpTo(vertical.position.maxScrollExtent);
            await tester.pump();
          }
          final double gutter = ZsMetrics.of(tester.element(areaFinder)).scrollGutter;
          final Rect row = tester.getRect(_rowOf('line 40 ${'.' * 120}', layout));
          expect(row.bottom, lessThanOrEqualTo(tester.getRect(areaFinder).bottom - gutter));
        },
      );
    }
  }

  testWidgets('a CRLF line loses its \\r; a last line without its newline gets jj\'s marker in both layouts', (
    tester,
  ) async {
    for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
      await tester.pumpWidget(
        view(
          _file(
            hunks: <Hunk>[
              _hunk(<HunkLine>[_line('-   1     |[-dos\r-]'), _line('+        1|{+end+}', newline: false)]),
            ],
          ),
          layout: layout,
        ),
      );
      expect(find.text('dos'), findsOneWidget, reason: '$layout');
      expect(find.text('end'), findsOneWidget);
      expect(find.text(noNewlineMarker), findsOneWidget, reason: '$layout');
      if (layout == DiffLayoutSetting.unified) {
        expect(
          tester.getTopLeft(find.text(noNewlineMarker)).dx,
          tester.getTopLeft(find.text('end')).dx,
          reason: 'the marker starts where the line text starts',
        );
      }
    }
  });

  testWidgets('a mode change with hunks shows the mode note above them', (tester) async {
    await tester.pumpWidget(
      view(
        _file(
          modeChange: true,
          hunks: <Hunk>[
            _hunk(<HunkLine>[_line('+        1|{+x+}')]),
          ],
        ),
      ),
    );
    expect(find.text('Executable bit changed'), findsOneWidget);
    expect(find.text('x'), findsOneWidget);
    expect(find.text(noNewlineMarker), findsNothing, reason: 'every line ends in its newline');
  });

  for (final (String name, FileDiff file, String text) in <(String, FileDiff, String)>[
    ('binary', _file(binary: true), 'Binary file'),
    ('mode-only', _file(modeChange: true), 'Executable bit changed'),
    ('hunk-less', _file(), 'No line changes'),
  ]) {
    testWidgets('a $name file shows "$text"', (tester) async {
      await tester.pumpWidget(view(file));
      expect(find.text(text), findsOneWidget);
    });
  }

  group('Story 10.38: parts and pinned numbers', () {
    const s1 = HunkKey(oldStart: 1, oldCount: 1, newStart: 1, newCount: 1);
    const s2 = HunkKey(oldStart: 5, oldCount: 1, newStart: 5, newCount: 2);
    const s3 = HunkKey(oldStart: 9, oldCount: 0, newStart: 10, newCount: 1);
    Hunk parts(List<HunkKey> sections) => Hunk(
      before: (start: 0, end: 11),
      after: (start: 0, end: 12),
      symbol: null,
      sections: sections,
      removed: 2,
      added: 4,
      lines: <HunkLine>[
        _line('    1    1|c1'),
        _line('-   2     |[-old 2-]'),
        _line('+        2|{+new 2+}'),
        _line('    3    3|c3'),
        _line('-   6     |[-old 6-]'),
        _line('+        6|{+new 6a+}'),
        _line('+        7|{+new 6b+}'),
        _line('   10   10|c10'),
        _line('+       11|{+new 11+}'),
      ],
    );

    test('a line belongs to the section whose range holds its number − 1; context to none', () {
      List<int?> lineParts(Hunk hunk) => <int?>[for (final DiffRow row in exactRows(hunk)) (row as DiffLineRow).part];
      expect(lineParts(parts(const <HunkKey>[s1, s2, s3])), <int?>[null, 0, 0, null, 1, 1, 1, null, 2]);
      expect(lineParts(parts(const <HunkKey>[s1])), <int?>[null, 0, 0, null, null, null, null, null, null]);
    });

    Widget picks(
      List<HunkKey> sections, {
      Set<HunkKey> picked = const <HunkKey>{},
      DiffLayoutSetting layout = DiffLayoutSetting.unified,
      ValueChanged<HunkKey>? onPart,
      String fingerprint = 'f',
    }) => shellHost(
      SizedBox(
        width: 420,
        child: InspectorDiffView(
          path: 'src/main.rs',
          diff: _file(hunks: <Hunk>[parts(sections)], fingerprint: fingerprint),
          error: null,
          layout: layout,
          onLayoutChanged: (_) {},
          partPicked: picked.contains,
          onPartToggled: onPart ?? (_) {},
        ),
      ),
    );
    Finder partBoxes() => find.bySemanticsIdentifier('inspector-part-check');

    testWidgets('three parts: no header, one checkbox per part on its first changed row, the edge on the picked part', (
      tester,
    ) async {
      final toggled = <HunkKey>[];
      final Finder partCount = find.text('3 parts');
      final Finder boxes = partBoxes();
      final Finder thirdBox = boxes.at(2);
      final Matcher threeBoxes = findsNWidgets(3);
      await tester.pumpWidget(picks(const <HunkKey>[s1, s2, s3], picked: <HunkKey>{s2}, onPart: toggled.add));
      expect(partCount, findsNothing);
      expect(find.byKey(const ValueKey<String>('inspector-hunk-header')), findsNothing);
      expect(boxes, threeBoxes);
      // Each box sits on its part's first changed row.
      for (final (int i, String text) in <(int, String)>[(0, 'old 2'), (1, 'old 6'), (2, 'new 11')]) {
        expect(
          tester.getCenter(partBoxes().at(i)).dy,
          closeTo(tester.getCenter(find.text(text)).dy, 2),
          reason: 'part ${i + 1} on "$text"',
        );
      }
      expect(
        <bool>[
          for (final t in <String>['c1', 'old 2', 'old 6', 'new 6b', 'c10', 'new 11']) _lit(tester, t),
        ],
        <bool>[
          false,
          false,
          true,
          true,
          false,
          false,
        ],
      );
      await tester.tap(thirdBox);
      await tester.pump();
      expect(toggled, <HunkKey>[s3]);

      toggled.clear();
      await tester.pumpWidget(
        picks(
          const <HunkKey>[s1, s2, s3],
          picked: <HunkKey>{s2},
          layout: DiffLayoutSetting.sideBySide,
          onPart: toggled.add,
        ),
      );
      expect(boxes, threeBoxes, reason: 'side by side: the gutter leads the row');
      expect(partCount, findsNothing);
      // Side by side the strip sits on each row; a row whose left cell is empty takes its right line's part.
      expect(
        <bool>[
          for (final t in <String>['c1', 'old 2', 'old 6', 'new 6b', 'c10', 'new 11'])
            _lit(tester, t, DiffLayoutSetting.sideBySide),
        ],
        <bool>[false, false, true, true, false, false],
      );
      await tester.tap(partBoxes().at(1));
      await tester.pump();
      await tester.tap(thirdBox);
      await tester.pump();
      expect(toggled, <HunkKey>[s2, s3]);
    });

    testWidgets('one part: its one checkbox in the gutter, on its first changed row; no hunk checkbox', (tester) async {
      await tester.pumpWidget(picks(const <HunkKey>[s1]));
      expect(partBoxes(), findsOneWidget);
      expect(find.bySemanticsIdentifier('inspector-hunk-check'), findsNothing);
      expect(tester.getCenter(partBoxes()).dy, closeTo(tester.getCenter(find.text('old 2')).dy, 2));
    });

    testWidgets('the pointer on a part checkbox lights the strip on its rows; leaving removes it (both layouts)', (
      tester,
    ) async {
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
        await tester.pumpWidget(picks(const <HunkKey>[s1, s2, s3], layout: layout));
        bool on(String text) => _lit(tester, text, layout);
        const texts = <String>['old 2', 'old 6', 'new 6b', 'c10'];
        expect(<bool>[for (final t in texts) on(t)], <bool>[false, false, false, false]);
        await mouse.moveTo(tester.getCenter(partBoxes().at(1)));
        await tester.pump();
        expect(<bool>[for (final t in texts) on(t)], <bool>[false, true, true, false], reason: '$layout: part 2');
        await mouse.moveTo(Offset.zero);
        await tester.pump();
        expect(<bool>[for (final t in texts) on(t)], <bool>[false, false, false, false], reason: '$layout: left');
      }
    });

    testWidgets('a reload under the pointer drops the hover: the hovered part index is not carried to new parts', (
      tester,
    ) async {
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      bool on(String text) => _lit(tester, text);
      await tester.pumpWidget(picks(const <HunkKey>[s1, s2, s3]));
      await mouse.moveTo(tester.getCenter(partBoxes().at(1)));
      await tester.pump();
      expect(on('new 6b'), isTrue, reason: 'part 2 hovered');
      // A new diff in which part index 1 is the run at line 11: no exit fires for the box that went.
      await tester.pumpWidget(picks(const <HunkKey>[s2, s3], fingerprint: 'g'));
      await tester.pump();
      expect(on('new 11'), isFalse, reason: 'the stale hover does not light the new part 2');
    });

    testWidgets('scrolled fully right, a short line keeps its numbers and part checkbox at the left edge', (
      tester,
    ) async {
      final toggled = <HunkKey>[];
      final FileDiff file = _file(
        hunks: <Hunk>[
          Hunk(
            before: (start: 0, end: 2),
            after: (start: 0, end: 2),
            symbol: null,
            sections: const <HunkKey>[
              HunkKey(oldStart: 0, oldCount: 1, newStart: 0, newCount: 1),
              HunkKey(oldStart: 1, oldCount: 1, newStart: 1, newCount: 1),
            ],
            removed: 0,
            added: 2,
            lines: <HunkLine>[
              _line('+        1|{+let message = "a line long enough to leave the inspector on its right edge, far";+}'),
              _line('+        2|{+short+}'),
            ],
          ),
        ],
      );
      await tester.pumpWidget(
        shellHost(
          SizedBox(
            width: 420,
            height: 300,
            child: InspectorDiffView(
              path: 'src/main.rs',
              diff: file,
              error: null,
              layout: DiffLayoutSetting.unified,
              onLayoutChanged: (_) {},
              partPicked: (_) => false,
              onPartToggled: toggled.add,
            ),
          ),
        ),
      );
      final ScrollController horizontal = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea)).horizontalController!;
      expect(horizontal.position.maxScrollExtent, greaterThan(0));
      final double left = tester.getTopLeft(find.byType(InspectorDiffView)).dx;
      final Finder numberTwo = find.text('2');
      final Finder secondBox = partBoxes().at(1);
      final Offset numberBefore = tester.getTopLeft(numberTwo);
      final double numberAt = numberBefore.dx;
      final Offset boxBefore = tester.getTopLeft(secondBox);
      final double boxAt = boxBefore.dx;
      horizontal.jumpTo(horizontal.position.maxScrollExtent);
      await tester.pump();
      final Offset numberScrolled = tester.getTopLeft(numberTwo);
      expect(numberScrolled.dx, numberAt, reason: 'the number stays put');
      final Offset boxScrolled = tester.getTopLeft(secondBox);
      expect(boxScrolled.dx, boxAt, reason: 'the part checkbox too');
      expect(tester.getTopLeft(find.text('short')).dx, lessThan(numberAt), reason: 'the text scrolled under it');
      expect(numberAt, greaterThan(left), reason: 'inside the well');
      await tester.tap(secondBox);
      await tester.pump();
      expect(
        toggled,
        <HunkKey>[const HunkKey(oldStart: 1, oldCount: 1, newStart: 1, newCount: 1)],
        reason:
            'the pinned '
            'checkbox takes taps where it shows',
      );
    });

    testWidgets('in an unbounded column (the operation view) the view keeps its content height and scrolls sideways', (
      tester,
    ) async {
      await tester.pumpWidget(
        shellHost(
          SingleChildScrollView(
            child: SizedBox(
              width: 420,
              child: InspectorDiffView(
                path: 'src/main.rs',
                diff: _file(
                  hunks: <Hunk>[
                    _hunk(<HunkLine>[
                      _line(
                        '+        1|{+let message = "a line long enough to leave the inspector on its right edge";+}',
                      ),
                    ]),
                  ],
                ),
                error: null,
                layout: DiffLayoutSetting.unified,
                onLayoutChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final ZsScrollArea area = tester.widget(find.byType(ZsScrollArea));
      expect(area.controller!.hasClients, isFalse, reason: 'no vertical scroll of its own');
      expect(area.horizontalController!.position.maxScrollExtent, greaterThan(0));
      expect(tester.getSize(find.byType(InspectorDiffView)).height, lessThan(200), reason: 'its content height');
    });
  });

  group('Story 10.33 / 10.41: whitespace ignored', () {
    late ZsMenuController optionsMenu;
    setUp(() => optionsMenu = ZsMenuController());
    tearDown(() => optionsMenu.dispose());

    // The file as the ignoring read lists it: [specs]' lines in one hunk, and the whitespace-only lines.
    FileDiff ignoring(List<String> specs, {List<String> spaces = const <String>[]}) => FileDiff(
      path: 'src/main.rs',
      kind: FileChangeKind.modified,
      fromPath: null,
      binary: false,
      modeChange: false,
      sections: const <HunkKey>[],
      hunks: <Hunk>[
        if (specs.isNotEmpty) _hunk(<HunkLine>[for (final String spec in specs) _line(spec)]),
      ],
      removed: 0,
      added: 0,
      fingerprint: 'w',
      whitespaceLines: <HunkLine>[for (final String spec in spaces) _line(spec)],
    );
    Hunk sectioned(List<String> specs, List<HunkKey> sections, {({int start, int end}) before = (start: 0, end: 10)}) =>
        Hunk(
          before: before,
          after: before,
          symbol: null,
          sections: sections,
          removed: 0,
          added: 0,
          lines: <HunkLine>[for (final String spec in specs) _line(spec)],
        );
    FileDiff exactFile(List<Hunk> hunks) => FileDiff(
      path: 'src/main.rs',
      kind: FileChangeKind.modified,
      fromPath: null,
      binary: false,
      modeChange: false,
      sections: <HunkKey>[for (final Hunk hunk in hunks) ...hunk.sections],
      hunks: hunks,
      removed: 0,
      added: 0,
      fingerprint: 'f',
    );
    // A line row as `kind left right [pN]`, a gap as `gap count[+identical] [open] [fixed] [pN]`.
    List<String> shape(List<DiffRow> rows) => <String>[
      for (final DiffRow row in rows)
        switch (row) {
          DiffLineRow(:final HunkLine line, :final int? part) =>
            '${line.kind.name} ${line.left} ${line.right}${part == null ? '' : ' p$part'}',
          DiffGapRow(:final List<HunkLine> lines, :final bool open, :final bool hideable, :final int? part) =>
            'gap ${row.count}${lines.length == row.count ? '' : '+${lines.length - row.count}'}'
                '${open ? ' open' : ''}${hideable ? '' : ' fixed'}${part == null ? '' : ' p$part'}',
          DiffUnchangedRow() => 'unchanged ${row.count}',
        },
    ];

    test('the modes map to the reads: show all exact, amount -b, all -w', () {
      expect(diffWhitespaceOf(DiffWhitespaceSetting.showAll), DiffWhitespace.exact);
      expect(diffWhitespaceOf(DiffWhitespaceSetting.ignoreChangesInAmount), DiffWhitespace.ignoreSpaceChange);
      expect(diffWhitespaceOf(DiffWhitespaceSetting.ignoreAll), DiffWhitespace.ignoreAllSpace);
    });

    test('text_field at -w: one block, the exact range, +4 −1, the ignoring read\'s rows with one gap of 21, one '
        'part', () {
      final FileDiff read = _textFieldIgnoring();
      final List<DiffBlock> blocks = diffBlocks(_textFieldFile(), read);
      final DiffBlock block = blocks.single;
      expect((block.hunk.before, block.hunk.after), ((start: 0, end: 35), (start: 0, end: 38)));
      expect((block.hunk.added, block.hunk.removed), (4, 1));
      // Old 26–32 (section 2) pair with new 28–34 (section 1): one part of both sections, one checkbox.
      expect(block.parts, <List<HunkKey>>[_textFieldSections]);
      expect(block.hunk.sections, _textFieldSections);
      expect(block.hunk.lines, <HunkLine>[for (final Hunk hunk in read.hunks) ...hunk.lines]);
      expect(block.foldParts, isEmpty);
      final List<String> rows = shape(diffBlockRows(block));
      expect(rows, <String>[
        'context 1 1',
        'context 2 2',
        'context 3 3',
        'context 4 4',
        'changed 5 5 p0',
        'added null 6 p0',
        'changed 5 7 p0',
        'context 6 8 p0',
        'context 7 9 p0',
        'context 8 10 p0',
        'gap 21',
        'context 30 32 p0',
        'context 31 33 p0',
        'context 32 34 p0',
        // Exact context (old 25), in no section: the part above.
        'added null 35 p0',
        'context 33 36',
        'context 34 37',
        'context 35 38',
      ]);
      expect(rows.where((row) => row.startsWith('removed')), isEmpty, reason: 'nothing removed below buildCounter');
    });

    test('Show opens a gap: its row stays above old 9-29 / new 11-31; a pick opens every gap without Hide', () {
      final DiffBlock block = diffBlocks(_textFieldFile(), _textFieldIgnoring()).single;
      final List<DiffRow> open = diffBlockRows(block, opened: <int>{9});
      final int at = open.indexWhere((row) => row is DiffGapRow);
      expect(shape(open)[at], 'gap 21 open');
      expect(
        <(int?, int?)>[
          for (final DiffRow row in open.skip(at + 1).take(21)) ((row as DiffLineRow).line.left, row.line.right),
        ],
        <(int?, int?)>[for (var left = 9; left <= 29; left++) (left, left + 2)],
      );
      expect(shape(open)[at + 22], 'context 30 32 p0');
      expect(shape(diffBlockRows(block, opened: <int>{10})), contains('gap 21'), reason: 'keyed by its first line');
      expect(shape(diffBlockRows(block, revealed: true))[at], 'gap 21 open fixed');
    });

    test('a mixed part: the rows are the ignoring lines, a re-indent far from the change hides in a gap, the counts '
        'are the ignoring rows\'', () {
      const part = HunkKey(oldStart: 0, oldCount: 10, newStart: 0, newCount: 10);
      final List<DiffBlock> blocks = diffBlocks(
        exactFile(<Hunk>[
          sectioned(<String>['~   1    1|[-a-]{+A+}', '~   8    8|{+  +}h'], const <HunkKey>[part]),
        ]),
        ignoring(
          <String>['~   1    1|[-a-]{+A+}', '    2    2|b', '    3    3|c', '    4    4|d'],
          spaces: <String>['    8    8|{+  +}h'],
        ),
      );
      final DiffBlock block = blocks.single;
      expect((block.hunk.added, block.hunk.removed), (1, 1));
      expect(shape(diffBlockRows(block)), <String>[
        'changed 1 1 p0',
        'context 2 2',
        'context 3 3',
        'context 4 4',
        'gap 1',
      ]);
    });

    // `a b` → `a  b` five lines below a change: a whitespace-only part.
    const s1 = HunkKey(oldStart: 0, oldCount: 1, newStart: 0, newCount: 1);
    const s2 = HunkKey(oldStart: 5, oldCount: 1, newStart: 5, newCount: 1);
    final Hunk farHunk = sectioned(<String>['~   1    1|[-x-]{+X+}', '~   6    6|a{+ +} b'], const <HunkKey>[s1, s2]);

    test('a whitespace-only part far from any change: its run is its fold, Show opens it', () {
      final DiffBlock block = diffBlocks(
        exactFile(<Hunk>[farHunk]),
        ignoring(<String>['~   1    1|[-x-]{+X+}'], spaces: <String>['    6    6|a{+ +} b']),
      ).single;
      expect(block.hunk.sections, <HunkKey>[s1, s2]);
      expect(block.foldParts, <int>{1});
      expect(shape(diffBlockRows(block)), <String>['changed 1 1 p0', 'gap 1 p1']);
      expect(shape(diffBlockRows(block, opened: <int>{6})), <String>[
        'changed 1 1 p0',
        'gap 1 open p1',
        'context 6 6 p1',
      ]);
    });

    test('a run splits where a whitespace-only part\'s lines start', () {
      const mixed = HunkKey(oldStart: 0, oldCount: 5, newStart: 0, newCount: 5);
      const only = HunkKey(oldStart: 5, oldCount: 1, newStart: 5, newCount: 1);
      final DiffBlock block = diffBlocks(
        exactFile(<Hunk>[
          sectioned(
            <String>['~   1    1|[-x-]{+X+}', '~   5    5|{+ +}e', '~   6    6|{+ +}f'],
            const <HunkKey>[mixed, only],
          ),
        ]),
        ignoring(<String>['~   1    1|[-x-]{+X+}'], spaces: <String>['    5    5|{+ +}e', '    6    6|{+ +}f']),
      ).single;
      expect(shape(diffBlockRows(block)), <String>['changed 1 1 p0', 'gap 1', 'gap 1 p1']);
    });

    // A change at line 1, then x and y re-indented far below it with a blank line between (Ralph, 2a).
    const whole = HunkKey(oldStart: 0, oldCount: 40, newStart: 0, newCount: 40);
    final FileDiff blankExact = exactFile(<Hunk>[
      sectioned(<String>['~   1    1|[-a-]{+A+}'], const <HunkKey>[whole], before: (start: 0, end: 40)),
    ]);
    const blankSpaces = <String>['   10   10|{+  +}x', '   11   11|', '   12   12|{+  +}y'];

    test('a blank line between re-indented lines is hidden with them, not counted, and shown by Show so the numbers '
        'run on', () {
      final DiffBlock block = diffBlocks(
        blankExact,
        ignoring(<String>['~   1    1|[-a-]{+A+}', '    2    2|b'], spaces: blankSpaces),
      ).single;
      expect(shape(diffBlockRows(block)), <String>['changed 1 1 p0', 'context 2 2', 'gap 2+1']);
      expect(shape(diffBlockRows(block, opened: <int>{10})), <String>[
        'changed 1 1 p0',
        'context 2 2',
        'gap 2+1 open',
        'context 10 10 p0',
        'context 11 11 p0',
        'context 12 12 p0',
      ]);
    });

    test('a hidden run of identical lines only gets no gap row', () {
      // Its whitespace-only neighbours show (a context pair the CLI split over the alternation limit).
      final DiffBlock block = diffBlocks(
        blankExact,
        ignoring(<String>['~   1    1|[-a-]{+A+}', '   10   10|{+  +}x', '   12   12|{+  +}y'], spaces: blankSpaces),
      ).single;
      expect(shape(diffBlockRows(block)), <String>['changed 1 1 p0', 'context 10 10 p0', 'context 12 12 p0']);
    });

    test('a listed line shows when an ignoring line has its left or its right number', () {
      final DiffBlock block = diffBlocks(
        blankExact,
        ignoring(
          <String>['~   1    1|[-a-]{+A+}', '   10     |x', '        10|{+  +}x', '   11   11|', '   12   12|{+  +}y'],
          spaces: blankSpaces,
        ),
      ).single;
      expect(diffBlockRows(block).whereType<DiffGapRow>(), isEmpty, reason: 'line 10 shows split, as left and right');
    });

    // A real change in section A; old 6–7 removed (B) pair with new 8–9 added (C): B and C are tied.
    const sA = HunkKey(oldStart: 0, oldCount: 1, newStart: 0, newCount: 1);
    const sB = HunkKey(oldStart: 5, oldCount: 2, newStart: 5, newCount: 0);
    const sC = HunkKey(oldStart: 7, oldCount: 0, newStart: 7, newCount: 2);
    final FileDiff tiedExact = exactFile(<Hunk>[
      sectioned(
        <String>['~   1    1|[-a-]{+A+}', '-   6     |[-  x-]', '-   7     |[-  y-]', '+        8|{+    x+}'],
        const <HunkKey>[sA, sB, sC],
        before: (start: 0, end: 20),
      ),
    ]);
    final FileDiff tiedIgnoring = ignoring(
      <String>['~   1    1|[-a-]{+A+}', '    2    2|b'],
      spaces: <String>['    6    8|  {+  +}x', '    7    9|  {+  +}y'],
    );

    test('a listed pair whose sides lie in two sections ties them into one part', () {
      final DiffBlock block = diffBlocks(tiedExact, tiedIgnoring).single;
      expect(block.parts, <List<HunkKey>>[
        <HunkKey>[sA],
        <HunkKey>[sB, sC],
      ]);
      expect(block.hunk.sections, <HunkKey>[sA, sB, sC], reason: 'the hunk checkbox picks every part');
      expect(block.foldParts, <int>{1});
      expect(shape(diffBlockRows(block)), <String>['changed 1 1 p0', 'context 2 2', 'gap 2 p1']);
    });

    // The ignoring read matched s1's line elsewhere, so no row touches it: a pick of s2 alone would commit half a move.
    test('a section no row touches joins every section into one part', () {
      final DiffBlock block = diffBlocks(
        exactFile(<Hunk>[farHunk]),
        ignoring(<String>['~   6    6|[-a-]{+A+}']),
      ).single;
      expect(block.parts, <List<HunkKey>>[
        <HunkKey>[s1, s2],
      ]);
      expect(block.hunk.sections, <HunkKey>[s1, s2]);
      expect(block.foldParts, isEmpty);
    });

    test('a block whose rows touch no section is one part of every section', () {
      final DiffBlock block = diffBlocks(
        exactFile(<Hunk>[farHunk]),
        ignoring(<String>['~   3    3|[-c-]{+C+}']),
      ).single;
      expect(block.parts, <List<HunkKey>>[
        <HunkKey>[s1, s2],
      ]);
      expect(block.hunk.sections, <HunkKey>[s1, s2]);
      expect(block.foldParts, isEmpty, reason: 'a merged part is never a fold');
    });

    test('blocks place a line by its left number, an added line by its right, a header with the line before — with '
        'old and new starts that differ', () {
      const first = Hunk(
        before: (start: 0, end: 4),
        after: (start: 0, end: 6),
        symbol: null,
        sections: <HunkKey>[],
        removed: 0,
        added: 0,
        lines: <HunkLine>[],
      );
      const second = Hunk(
        before: (start: 10, end: 14),
        after: (start: 14, end: 18),
        symbol: null,
        sections: <HunkKey>[],
        removed: 0,
        added: 0,
        lines: <HunkLine>[],
      );
      final List<DiffBlock> blocks = diffBlocks(
        exactFile(<Hunk>[first, second]),
        ignoring(<String>['+       12|{+n+}', '-  11     |[-o-]', '#         |%%%%%%%']),
      );
      expect(blocks.map((block) => block.exact), <Hunk>[first, second]);
      expect(blocks.first.lines.map((line) => line.right), <int?>[12], reason: 'new 12 is before new 15');
      expect(blocks[1].lines.map((line) => line.kind), <HunkLineKind>[
        HunkLineKind.removed,
        HunkLineKind.conflictHeader,
      ], reason: 'old 11 is at or after old 11; the header follows it');
    });

    test('lines go to the last exact hunk starting at or before them; a block with nothing goes; none left when '
        'only whitespace changed', () {
      final Hunk first = sectioned(<String>['~   2    2|[-a-]{+A+}'], const <HunkKey>[], before: (start: 0, end: 4));
      final Hunk second = sectioned(<String>['~  12   12|[-b-]{+B+}'], const <HunkKey>[], before: (start: 10, end: 14));
      final Hunk third = sectioned(<String>['~  22   22|{+ +}c'], const <HunkKey>[], before: (start: 20, end: 24));
      final List<DiffBlock> blocks = diffBlocks(
        exactFile(<Hunk>[first, second, third]),
        ignoring(<String>['~   2    2|[-a-]{+A+}', '~  12   12|[-b-]{+B+}'], spaces: <String>['   11   11|{+ +}z']),
      );
      expect(blocks.map((block) => block.exact), <Hunk>[first, second], reason: 'the third has nothing');
      expect(blocks[1].whitespaceLines.single.left, 11);
      expect(shape(diffBlockRows(blocks[1])), <String>['gap 1', 'changed 12 12']);
      expect(diffBlocks(exactFile(<Hunk>[first]), ignoringOf('src/main.rs', null)), isEmpty);
      expect(ignoringOf('src/main.rs', null).hunks, isEmpty);
    });

    test('Story 10.55: parse_test at -w — old 171–173 and 190, context in the exact read, take A+B\'s part (the part '
        'above); C keeps its own; every changed row has a part', () {
      final DiffBlock block = diffBlocks(_parseTestFile(), _parseTestIgnoring()).single;
      expect(block.parts, <List<HunkKey>>[
        <HunkKey>[_parseA, _parseB],
        <HunkKey>[_parseC],
      ], reason: 'the pair 163 151 ties A and B; nothing ties C');
      final List<String> rows = shape(diffBlockRows(block));
      expect(rows, containsAllInOrder(<String>['removed 170 null p0', 'removed 171 null p0', 'removed 172 null p0']));
      expect(rows, containsAllInOrder(<String>['removed 173 null p0', 'removed 174 null p0']));
      expect(rows, containsAllInOrder(<String>['removed 189 null p0', 'removed 190 null p0', 'context 191 153']));
      expect(rows, contains('changed 194 156 p1'));
      expect(
        rows.where((row) => !row.startsWith('context') && !row.contains(' p')),
        isEmpty,
        reason: 'no changed row without a part',
      );
    });

    test('Story 10.55: a changed row in no section before every part takes the part below', () {
      // Old 1 shows as removed but lies in no section; the first part starts at old 3.
      const late = HunkKey(oldStart: 2, oldCount: 1, newStart: 2, newCount: 1);
      final DiffBlock block = diffBlocks(
        exactFile(<Hunk>[
          sectioned(<String>['    1    1|a', '    2    2|b', '~   3    3|[-c-]{+C+}'], const <HunkKey>[late]),
        ]),
        ignoring(<String>['-   1     |[-a-]', '    2    1|b', '~   3    3|[-c-]{+C+}']),
      ).single;
      expect(shape(diffBlockRows(block)), <String>['removed 1 null p0', 'context 2 1', 'changed 3 3 p0']);
    });

    test('the tied fixture at -w: two parts; the moved o line, exact context, takes the part above, right before the '
        "tied part's m line", () {
      final DiffBlock block = diffBlocks(_tiedExact(), _tiedIgnoring()).single;
      expect(block.parts, <List<HunkKey>>[
        <HunkKey>[_tiedS0],
        <HunkKey>[_tiedS1, _tiedS2],
      ]);
      final List<DiffRow> rows = diffBlockRows(block);
      expect(shape(rows), <String>[
        'changed 1 1 p0',
        'context 2 2',
        'removed 3 null p0',
        'added null 3 p1',
        'context 4 4 p1',
        'added null 5 p1',
      ]);
      expect(
        <bool>[for (final DiffLineRow row in rows.whereType<DiffLineRow>()) row.joined],
        <bool>[
          false,
          false,
          true,
          false,
          false,
          true,
        ],
        reason: 'the moved o line, both its sides, is joined',
      );
    });

    test('without the ignoring read every exact line shows with its part', () {
      expect(shape(exactRows(farHunk)), <String>['changed 1 1 p0', 'changed 6 6 p1']);
    });

    test('the options menu: whitespace rows with jj\'s commands, the context choices with an off-list value in order, '
        'none checked while unreadable, then the note', () {
      final AppLocalizations strings = platformStrings();
      final changed = <Object>[];
      List<ZsMenuEntry> entries(int? context) => diffOptionsEntries(
        strings,
        whitespace: DiffWhitespaceSetting.ignoreChangesInAmount,
        onWhitespaceChanged: changed.add,
        contextLines: context,
        onContextLinesChanged: changed.add,
      );
      final List<ZsMenuEntry> atSeven = entries(7);
      final List<ZsMenuItem> items = atSeven.whereType<ZsMenuItem>().toList();
      expect(
        <String?>[for (final ZsMenuItem item in items.take(3)) item.cmd],
        <String>[
          'jj diff',
          'jj diff -b',
          'jj diff -w',
        ],
      );
      expect(<bool?>[for (final ZsMenuItem item in items.take(3)) item.checked], <bool>[false, true, false]);
      expect(
        <String>[for (final ZsMenuItem item in items.skip(3)) item.label],
        <String>[
          '0',
          '1',
          '2',
          '3',
          '5',
          '7',
          '10',
          '20',
        ],
      );
      expect(items.firstWhere((item) => item.label == '7').checked, isTrue);
      expect(items.firstWhere((item) => item.label == '3').shortcut, 'jj’s default');
      expect(atSeven.last, isA<ZsMenuNote>());
      expect(atSeven.whereType<ZsMenuHeader>().map((h) => h.label), <String>['Whitespace', 'Context lines']);
      final List<ZsMenuItem> unreadable = entries(null).whereType<ZsMenuItem>().skip(3).toList();
      expect(unreadable.map((item) => item.label), <String>['0', '1', '2', '3', '5', '10', '20']);
      expect(unreadable.where((item) => item.checked ?? false), isEmpty);
      items[2].onSelected!();
      items.firstWhere((item) => item.label == '10').onSelected!();
      expect(changed, <Object>[DiffWhitespaceSetting.ignoreAll, 10]);
    });

    Widget wsView({
      Hunk? hunk,
      FileDiff? exact,
      FileDiff? ignoring,
      Set<HunkKey> picked = const <HunkKey>{},
      ValueChanged<HunkKey>? onPart,
      DiffLayoutSetting layout = DiffLayoutSetting.unified,
      DiffWhitespaceSetting whitespace = DiffWhitespaceSetting.ignoreAll,
      int? context = 3,
      ValueChanged<DiffWhitespaceSetting>? onWhitespace,
      ValueChanged<int>? onContext,
      bool picks = true,
      ZsAppearance appearance = const ZsAppearance(),
      DiffLineMenu? lineMenu,
      bool scrollTogether = true,
      ValueChanged<bool>? onScrollTogether,
    }) => shellHost(
      appearance: appearance,
      SizedBox(
        width: 520,
        child: InspectorDiffView(
          path: 'src/main.rs',
          diff:
              exact ??
              FileDiff(
                path: 'src/main.rs',
                kind: FileChangeKind.modified,
                fromPath: null,
                binary: false,
                modeChange: false,
                sections: hunk!.sections,
                hunks: <Hunk>[hunk],
                removed: 1,
                added: 1,
                fingerprint: 'f',
              ),
          error: null,
          layout: layout,
          onLayoutChanged: (_) {},
          partPicked: picks ? picked.contains : null,
          onPartToggled: onPart ?? (_) {},
          whitespace: whitespace,
          onWhitespaceChanged: onWhitespace ?? (_) {},
          optionsMenu: optionsMenu,
          ignoring: whitespace == DiffWhitespaceSetting.showAll ? null : ignoring,
          contextLines: context,
          onContextLinesChanged: onContext ?? (_) {},
          lineMenu: lineMenu,
          scrollTogether: scrollTogether,
          onScrollTogetherChanged: onScrollTogether,
        ),
      ),
    );
    // `a b` → `a  b`: one part that changed only in whitespace; the ignoring read lists no line, only the pair.
    const s = HunkKey(oldStart: 1, oldCount: 1, newStart: 1, newCount: 1);
    final Hunk amount = sectioned(<String>['    1    1|x', '~   2    2|a{+ +} b', '    3    3|y'], const <HunkKey>[s]);
    final FileDiff unchanged = ignoring(const <String>[], spaces: <String>['    2    2|a{+ +} b']);
    // No text of a diff line is dimmed any more (Story 10.41).
    bool anyDimmed() => find.byType(Opacity).evaluate().any((element) => (element.widget as Opacity).opacity == .62);

    testWidgets('a whitespace-only part: one hatched row with its checkbox; Show opens it in place with Hide, still '
        'hatched with the checkbox; Hide folds it again', (tester) async {
      final toggled = <HunkKey>[];
      final Finder foldRow = find.text('⋯ 1 line changed whitespace only');
      final Finder spacedLine = find.text('a  b');
      final Finder foldCheck = find.bySemanticsIdentifier('inspector-fold-check');
      await tester.pumpWidget(wsView(hunk: amount, ignoring: unchanged, onPart: toggled.add));
      expect(foldRow, findsOneWidget);
      expect(spacedLine, findsNothing);
      expect(foldCheck, findsOneWidget);
      await tester.tap(foldCheck);
      await tester.pump();
      expect(toggled, <HunkKey>[s]);

      await tester.tap(find.bySemanticsIdentifier('inspector-fold-show'));
      await tester.pump();
      expect(spacedLine, findsOneWidget);
      expect(anyDimmed(), isFalse);
      expect(find.text('1 line with only whitespace changes'), findsOneWidget);
      expect(foldCheck, findsOneWidget, reason: 'open, it keeps the checkbox');
      expect(
        tester.getTopLeft(find.text('1 line with only whitespace changes')).dy,
        lessThan(tester.getTopLeft(spacedLine).dy),
        reason: 'the row stays above its lines',
      );
      await tester.tap(find.bySemanticsIdentifier('inspector-gap-hide'));
      await tester.pump();
      expect(spacedLine, findsNothing);
      expect(foldRow, findsOneWidget);

      // Without picks the row has no checkbox; side by side it is a full-width row too.
      await tester.pumpWidget(
        wsView(hunk: amount, ignoring: unchanged, picks: false, layout: DiffLayoutSetting.sideBySide),
      );
      expect(foldRow, findsOneWidget);
      expect(foldCheck, findsNothing);
    });

    testWidgets('a file that changed only in whitespace has no unchanged gap at -w (jj prints no context for it); '
        'exact it has its gaps', (tester) async {
      final exact = FileDiff(
        path: 'src/main.rs',
        kind: FileChangeKind.modified,
        fromPath: null,
        binary: false,
        modeChange: false,
        sections: amount.sections,
        hunks: <Hunk>[amount],
        removed: 1,
        added: 1,
        fingerprint: 'f',
        leftLineCount: 10,
      );
      await tester.pumpWidget(wsView(exact: exact, ignoring: unchanged));
      expect(find.text('⋯ 1 line changed whitespace only'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('inspector-unchanged-text')), findsNothing);
      await tester.pumpWidget(wsView(exact: exact, whitespace: DiffWhitespaceSetting.showAll));
      expect(find.text('7 unchanged lines'), findsOneWidget, reason: 'lines 4 to 10');
    });

    testWidgets('text_field unified: the ignoring read\'s rows, one gap of 21 with Show, no header, one checkbox; Show '
        'and Hide', (tester) async {
      await tester.pumpWidget(wsView(exact: _textFieldFile(), ignoring: _textFieldIgnoring()));
      expect(find.textContaining('@@'), findsNothing);
      expect(find.text('+4'), findsNothing);
      expect(find.bySemanticsIdentifier('inspector-hunk-check'), findsNothing);
      expect(find.bySemanticsIdentifier('inspector-part-check'), findsOneWidget, reason: 'one part: one checkbox');
      expect(
        tester.getCenter(find.bySemanticsIdentifier('inspector-part-check')).dy,
        closeTo(tester.getCenter(find.text('    return Semantics(')).dy, 2),
        reason: 'on its first changed row',
      );
      final Finder gapRow = find.text('21 more lines with only whitespace changes');
      final Finder focusLine = find.text('        focusNode: focusNode,');
      final Finder eleven = find.text('11');
      expect(gapRow, findsOneWidget);
      expect(find.text('        controller: controller,'), findsOneWidget, reason: 'in the context, marked');
      expect(focusLine, findsNothing, reason: 'hidden in the gap');
      expect(eleven, findsNothing);
      expect(find.text('      onChanged: onChanged,'), findsNothing, reason: 'no exact line mixed in');
      expect(paintedWordMarks(tester, ZsColors.night)['        controller: controller,'], <String>['+  ']);
      expect(anyDimmed(), isFalse);

      await tester.tap(find.bySemanticsIdentifier('inspector-gap-show'));
      await tester.pump();
      expect(find.text('21 lines with only whitespace changes'), findsOneWidget);
      expect(focusLine, findsOneWidget);
      expect(eleven, findsNWidgets(2), reason: 'new 11 (old 9) and old 11 (new 13), with both numbers');
      await tester.tap(find.bySemanticsIdentifier('inspector-gap-hide'));
      await tester.pump();
      expect(gapRow, findsOneWidget);
      expect(focusLine, findsNothing);
    });

    testWidgets('a whitespace gap opened before the diff changes shows closed in the new diff', (tester) async {
      await tester.pumpWidget(wsView(exact: _textFieldFile(), ignoring: _textFieldIgnoring()));
      await tester.tap(find.bySemanticsIdentifier('inspector-gap-show'));
      await tester.pump();
      expect(find.text('        focusNode: focusNode,'), findsOneWidget, reason: 'opened');
      await tester.pumpWidget(
        wsView(
          exact: _textFieldFile(fingerprint: 'another'),
          ignoring: _textFieldIgnoring(),
        ),
      );
      expect(find.text('21 more lines with only whitespace changes'), findsOneWidget, reason: 'closed in the new diff');
      expect(find.text('        focusNode: focusNode,'), findsNothing);
    });

    testWidgets('text_field: the pointer on the one checkbox lights the strip to its last row, across the gap row', (
      tester,
    ) async {
      await tester.pumpWidget(wsView(exact: _textFieldFile(), ignoring: _textFieldIgnoring()));
      bool edged(String text) => _lit(tester, text);
      const rows = <String>[
        '    return Semantics(',
        '21 more lines with only whitespace changes',
        '        buildCounter: buildCounter,',
        '  }',
      ];
      expect(<bool>[for (final row in rows) edged(row)], <bool>[false, false, false, false]);
      final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(find.bySemanticsIdentifier('inspector-part-check')));
      addTearDown(mouse.removePointer);
      await tester.pump();
      expect(<bool>[for (final row in rows) edged(row)], <bool>[true, true, true, false]);
      await mouse.moveTo(tester.getCenter(find.text('  }')));
      await tester.pump();
      expect(<bool>[for (final row in rows) edged(row)], <bool>[false, false, false, false]);
    });

    testWidgets('text_field: the one checkbox picks both tied sections; a pick opens the gap without Hide', (
      tester,
    ) async {
      final toggled = <HunkKey>[];
      final FileDiff exact = _textFieldFile();
      final FileDiff ignoringSpace = _textFieldIgnoring();
      await tester.pumpWidget(wsView(exact: exact, ignoring: ignoringSpace, onPart: toggled.add));
      await tester.tap(find.bySemanticsIdentifier('inspector-part-check'));
      await tester.pump();
      expect(toggled, _textFieldSections, reason: 'the same sections the old header box picked');
      await tester.pumpWidget(
        wsView(exact: exact, ignoring: ignoringSpace, picked: <HunkKey>{_textFieldSections.first}),
      );
      expect(find.text('21 lines with only whitespace changes'), findsOneWidget);
      expect(find.text('        focusNode: focusNode,'), findsOneWidget);
      expect(find.bySemanticsIdentifier('inspector-gap-hide'), findsNothing);
      expect(find.bySemanticsIdentifier('inspector-gap-show'), findsNothing);
    });

    for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
      testWidgets('Story 10.55: $layout parse_test at -w with A+B picked — every row from new 144 to old 190 carries '
          'the part\'s picked strip, no gap; C\'s row its own unpicked strip', (tester) async {
        await tester.pumpWidget(
          wsView(
            exact: _parseTestFile(),
            ignoring: _parseTestIgnoring(),
            picked: <HunkKey>{_parseA, _parseB},
            layout: layout,
          ),
        );
        final Color accent = ZsColors.night.accentLine;
        final unified = layout == DiffLayoutSetting.unified;
        // Each row by its text: unified the line's, side by side its left cell's.
        final ignoringLines = <HunkLine>[for (final Hunk hunk in _parseTestIgnoring().hunks) ...hunk.lines];
        final int from = ignoringLines.indexWhere((line) => line.left == null && line.right == 144);
        final int to = ignoringLines.indexWhere((line) => line.left == 190);
        final texts = <String>[
          for (final HunkLine line in ignoringLines.sublist(from, to + 1))
            if (unified)
              line.text.trimRight()
            else if (line.left case final int left)
              if (line.kind == HunkLineKind.context) 'w$left' else 'o$left',
        ];
        expect(texts, hasLength(unified ? 48 : 47));
        expect(
          <String>[
            for (final String text in texts)
              if (_stripOf(tester, _rowOf(text, layout))?.pick != accent) text,
          ],
          isEmpty,
          reason: 'rows without the picked strip',
        );
        final ({Color pick, Color grip})? c = _stripOf(tester, _rowOf(unified ? 'o194n156' : 'o194', layout));
        expect(c, isNotNull, reason: 'C has its own part');
        expect(c!.pick.a, 0, reason: 'C is not picked');
        expect(find.bySemanticsIdentifier('inspector-part-check'), findsNWidgets(2), reason: 'A+B and C');
      });
    }

    testWidgets("side by side at -w with the tied part picked: the row pairing the moved o line with the tied part's m "
        "line carries the tied part's picked strip and its checkbox; a→A its own unpicked strip", (tester) async {
      await tester.pumpWidget(
        wsView(
          exact: _tiedExact(),
          ignoring: _tiedIgnoring(),
          picked: <HunkKey>{_tiedS1, _tiedS2},
          layout: DiffLayoutSetting.sideBySide,
        ),
      );
      final Finder checks = find.bySemanticsIdentifier('inspector-part-check');
      final Finder paired = _rowOf('m1 m2 m3 m4', DiffLayoutSetting.sideBySide);
      final Finder first = _rowOf('A', DiffLayoutSetting.sideBySide);
      expect(
        find.descendant(of: paired, matching: find.text('o1 o2 o3 o4')),
        findsOneWidget,
        reason: 'one row',
      );
      expect(_stripOf(tester, paired)?.pick, ZsColors.night.accentLine, reason: "the tied part's picked strip");
      expect(
        find.descendant(of: paired, matching: checks),
        findsOneWidget,
        reason: "the tied part's checkbox",
      );
      expect(_stripOf(tester, first)?.pick.a, 0, reason: 'a→A is not picked');
      expect(find.descendant(of: first, matching: checks), findsOneWidget);
      expect(checks, findsNWidgets(2));
    });

    testWidgets("side by side, a joined cell alone keeps its part: the tied fixture's added o line (new 5) carries the "
        "tied part's picked strip", (tester) async {
      await tester.pumpWidget(
        wsView(
          exact: _tiedExact(),
          ignoring: _tiedIgnoring(),
          picked: <HunkKey>{_tiedS1, _tiedS2},
          layout: DiffLayoutSetting.sideBySide,
        ),
      );
      // The o line shows twice, old 3 (left, paired with the m line) and new 5 (right, alone): the last is new 5.
      final Finder alone = find
          .ancestor(of: find.text('o1 o2 o3 o4').last, matching: find.byType(IntrinsicHeight))
          .first;
      expect(
        find.descendant(of: alone, matching: find.text('5')),
        findsOneWidget,
        reason: 'the row of new 5',
      );
      expect(_stripOf(tester, alone)?.pick, ZsColors.night.accentLine);
    });

    // Exact: old `c P x Q z` → new `c x R z`: P removed (S0), Q→R (S1). The `-w` read is shaped by hand so that x
    // moves: removed as old 3 and added as new 2, both in no section, so each takes the part of the row above it.
    const rowS0 = HunkKey(oldStart: 1, oldCount: 1, newStart: 1, newCount: 0);
    const rowS1 = HunkKey(oldStart: 3, oldCount: 1, newStart: 2, newCount: 1);
    final FileDiff ownLeftExact = exactFile(<Hunk>[
      sectioned(
        <String>['    1    1|c', '-   2     |[-P-]', '    3    2|x', '~   4    3|[-Q-]{+R+}', '    5    4|z'],
        const <HunkKey>[rowS0, rowS1],
      ),
    ]);
    final FileDiff ownLeftIgnoring = ignoring(<String>[
      '    1    1|c',
      '-   2     |[-P-]',
      '-   3     |[-x-]',
      '-   4     |[-Q-]',
      '+        2|{+x+}',
      '+        3|{+R+}',
      '    5    4|z',
    ]);

    testWidgets('side by side, a removed line of its own part paired with a joined added line: the row has the removed '
        "line's part", (tester) async {
      final List<DiffRow> rows = diffBlockRows(diffBlocks(ownLeftExact, ownLeftIgnoring).single);
      expect(shape(rows), <String>[
        'context 1 1',
        'removed 2 null p0',
        'removed 3 null p0',
        'removed 4 null p1',
        'added null 2 p1',
        'added null 3 p1',
        'context 5 4',
      ]);
      expect(
        <bool>[for (final DiffLineRow row in rows.whereType<DiffLineRow>()) row.joined],
        <bool>[false, false, true, false, true, false, false],
        reason: 'x, both its sides, is joined',
      );
      await tester.pumpWidget(
        wsView(
          exact: ownLeftExact,
          ignoring: ownLeftIgnoring,
          picked: <HunkKey>{rowS1},
          layout: DiffLayoutSetting.sideBySide,
        ),
      );
      final Finder checks = find.bySemanticsIdentifier('inspector-part-check');
      // Old 2 (P, S0's) pairs with new 2 (x, joined to S1's part).
      final Finder paired = _rowOf('P', DiffLayoutSetting.sideBySide);
      expect(
        find.descendant(of: paired, matching: find.text('x')),
        findsOneWidget,
        reason: 'one row',
      );
      expect(_stripOf(tester, paired)?.pick.a, 0, reason: "P's part, not picked");
      expect(
        find.descendant(of: paired, matching: checks),
        findsOneWidget,
        reason: "P's part's checkbox",
      );
      expect(_stripOf(tester, _rowOf('R', DiffLayoutSetting.sideBySide))?.pick, ZsColors.night.accentLine);
      expect(checks, findsNWidgets(2));
    });

    // Exact: old `a c x Q z` → new `A c x z`: a→A (S0), Q removed (S1). The `-w` read is shaped by hand so that x
    // moves: removed as old 3 (joined to a→A's part, the part above) and added as new 3 right after Q (joined to Q's).
    const bothS0 = HunkKey(oldStart: 0, oldCount: 1, newStart: 0, newCount: 1);
    const bothS1 = HunkKey(oldStart: 3, oldCount: 1, newStart: 3, newCount: 0);
    final FileDiff bothExact = exactFile(<Hunk>[
      sectioned(
        <String>['~   1    1|[-a-]{+A+}', '    2    2|c', '    3    3|x', '-   4     |[-Q-]', '    5    4|z'],
        const <HunkKey>[bothS0, bothS1],
      ),
    ]);
    final FileDiff bothIgnoring = ignoring(<String>[
      '~   1    1|[-a-]{+A+}',
      '    2    2|c',
      '-   3     |[-x-]',
      '-   4     |[-Q-]',
      '+        3|{+x+}',
      '    5    4|z',
    ]);

    testWidgets("side by side, two joined cells paired: the row has the left cell's part", (tester) async {
      final List<DiffRow> rows = diffBlockRows(diffBlocks(bothExact, bothIgnoring).single);
      expect(shape(rows), <String>[
        'changed 1 1 p0',
        'context 2 2',
        'removed 3 null p0',
        'removed 4 null p1',
        'added null 3 p1',
        'context 5 4',
      ]);
      expect(
        <bool>[for (final DiffLineRow row in rows.whereType<DiffLineRow>()) row.joined],
        <bool>[false, false, true, false, true, false],
        reason: 'x, both its sides, is joined',
      );
      await tester.pumpWidget(
        wsView(
          exact: bothExact,
          ignoring: bothIgnoring,
          picked: <HunkKey>{bothS1},
          layout: DiffLayoutSetting.sideBySide,
        ),
      );
      // Old 3 (x, joined to a→A's part) pairs with new 3 (x, joined to Q's part, which is picked).
      final Finder paired = _rowOf('x', DiffLayoutSetting.sideBySide);
      expect(
        find.descendant(of: paired, matching: find.text('x')),
        findsNWidgets(2),
        reason: 'one row',
      );
      expect(_stripOf(tester, paired)?.pick.a, 0, reason: "the left cell's part, a→A's, not picked");
      final Finder q = _rowOf('Q', DiffLayoutSetting.sideBySide);
      expect(_stripOf(tester, q)?.pick, ZsColors.night.accentLine);
      final Finder checks = find.bySemanticsIdentifier('inspector-part-check');
      expect(find.descendant(of: paired, matching: checks), findsNothing);
      expect(
        find.descendant(of: q, matching: checks),
        findsOneWidget,
        reason: "Q's part starts on its row",
      );
      expect(checks, findsNWidgets(2));
    });

    for (final ZsTheme theme in ZsTheme.values) {
      testWidgets('Story 10.55 on ${theme.name}: a context row\'s numbers are --rem-ln-ctx left, --add-ln-ctx right — '
          'both modes, both layouts (a whitespace-only pair at -w too); removed, added and changed rows keep theirs', (
        tester,
      ) async {
        final appearance = ZsAppearance(theme: theme);
        final colors = ZsColors.resolve(appearance);
        for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
          for (final whitespace in <DiffWhitespaceSetting>[
            DiffWhitespaceSetting.showAll,
            DiffWhitespaceSetting.ignoreAll,
          ]) {
            await tester.pumpWidget(
              wsView(
                exact: _parseTestFile(),
                ignoring: _parseTestIgnoring(),
                whitespace: whitespace,
                layout: layout,
                appearance: appearance,
              ),
            );
            final at = '$theme $layout $whitespace';
            // The ink of [number] on the row showing [text]; the right column's when the row holds it twice.
            Color ink(String text, String number) => tester
                .widget<Text>(find.descendant(of: _rowOf(text, layout), matching: find.text(number)).last)
                .style!
                .color!;
            expect((ink('c195', '195'), ink('c195', '157')), (colors.remLnCtx, colors.addLnCtx), reason: at);
            expect(ink('o170', '170'), colors.rem, reason: '$at: removed');
            if (whitespace == DiffWhitespaceSetting.ignoreAll) {
              final pair = layout == DiffLayoutSetting.unified ? '  w164' : 'w164';
              expect((ink(pair, '164'), ink(pair, '152')), (colors.remLnCtx, colors.addLnCtx), reason: '$at: pair');
            } else {
              expect(ink('n145', '145'), colors.add, reason: '$at: added');
            }
            final changed = layout == DiffLayoutSetting.unified ? 'o194n156' : 'o194';
            expect((ink(changed, '194'), ink(changed, '156')), (colors.rem, colors.add), reason: '$at: changed');
          }
        }
      });
    }

    testWidgets('text_field side by side after Show: a whitespace-only line is a pair, the right cell marks the two '
        'spaces; the gap row is full width', (tester) async {
      await tester.pumpWidget(
        wsView(exact: _textFieldFile(), ignoring: _textFieldIgnoring(), layout: DiffLayoutSetting.sideBySide),
      );
      expect(find.byKey(const ValueKey<String>('inspector-gap-band')), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('inspector-gap-show'));
      await tester.pump();
      expect(find.text('      focusNode: focusNode,'), findsOneWidget, reason: 'the left cell');
      expect(find.text('        focusNode: focusNode,'), findsOneWidget, reason: 'the right cell');
      expect(paintedWordMarks(tester, ZsColors.night)['        focusNode: focusNode,'], <String>['+  ']);
    });

    testWidgets('a blank line inside a re-indented run: the gap counts 2, Show reveals x, the blank line and y with '
        'numbers 10, 11, 12', (tester) async {
      await tester.pumpWidget(
        wsView(
          exact: blankExact,
          ignoring: ignoring(<String>['~   1    1|[-a-]{+A+}', '    2    2|b'], spaces: blankSpaces),
          picks: false,
        ),
      );
      expect(find.text('2 more lines with only whitespace changes'), findsOneWidget);
      expect(find.bySemanticsLabel('Show 2 lines with only whitespace changes'), findsOneWidget);
      expect(find.text('11'), findsNothing);
      await tester.tap(find.bySemanticsIdentifier('inspector-gap-show'));
      await tester.pump();
      expect(find.text('2 lines with only whitespace changes'), findsOneWidget);
      expect(find.bySemanticsLabel('Hide 2 lines with only whitespace changes'), findsOneWidget);
      for (final number in <String>['10', '11', '12']) {
        expect(find.text(number), findsNWidgets(2), reason: 'line $number with both numbers: no jump');
      }
      expect(find.text('  x'), findsOneWidget);
      expect(find.text('  y'), findsOneWidget);
    });

    testWidgets('a tied part: its checkbox is three-state over its sections and toggles them together; no "2 parts" '
        'pill', (tester) async {
      final toggled = <HunkKey>[];
      bool? fold() => tester
          .widget<ZsCheckbox>(find.byWidgetPredicate((w) => w is ZsCheckbox && w.identifier == 'inspector-fold-check'))
          .value;
      await tester.pumpWidget(
        wsView(exact: tiedExact, ignoring: tiedIgnoring, picked: <HunkKey>{sB}, onPart: toggled.add),
      );
      final Finder foldCheck = find.bySemanticsIdentifier('inspector-fold-check');
      expect(find.text('2 parts'), findsNothing);
      expect(find.bySemanticsIdentifier('inspector-part-check'), findsOneWidget);
      final bool? foldMixed = fold();
      expect(foldMixed, isNull, reason: 'one of its two sections');
      await tester.tap(foldCheck);
      await tester.pump();
      expect(toggled, <HunkKey>[sC], reason: 'mixed → all');

      toggled.clear();
      await tester.pumpWidget(wsView(exact: tiedExact, ignoring: tiedIgnoring, onPart: toggled.add));
      final bool? foldNone = fold();
      expect(foldNone, isFalse);
      await tester.tap(foldCheck);
      await tester.pump();
      expect(toggled, <HunkKey>[sB, sC], reason: 'none → all');

      toggled.clear();
      await tester.pumpWidget(
        wsView(exact: tiedExact, ignoring: tiedIgnoring, picked: <HunkKey>{sB, sC}, onPart: toggled.add),
      );
      final bool? foldAll = fold();
      expect(foldAll, isTrue);
      await tester.tap(foldCheck);
      await tester.pump();
      expect(toggled, <HunkKey>[sB, sC], reason: 'all → none');
    });

    testWidgets('a tied part with a real change: its part checkbox names its new-side lines, is three-state over its '
        'sections and toggles them together', (tester) async {
      // B (old 6–7 removed) and C (new 8–10 added) tie through the pairs 6↔8 and 7↔9; new 10 is a real change in C.
      const sC3 = HunkKey(oldStart: 7, oldCount: 0, newStart: 7, newCount: 3);
      final FileDiff exact = exactFile(<Hunk>[
        sectioned(
          <String>[
            '~   1    1|[-a-]{+A+}',
            '-   6     |[-  x-]',
            '-   7     |[-  y-]',
            '+        8|{+    x+}',
            '+        9|{+    y+}',
            '+       10|{+z+}',
          ],
          const <HunkKey>[sA, sB, sC3],
          before: (start: 0, end: 20),
        ),
      ]);
      final FileDiff ignoringFile = ignoring(
        <String>['~   1    1|[-a-]{+A+}', '    2    2|b', '+       10|{+z+}'],
        spaces: <String>['    6    8|  {+  +}x', '    7    9|  {+  +}y'],
      );
      final DiffBlock block = diffBlocks(exact, ignoringFile).single;
      expect(block.parts, <List<HunkKey>>[
        <HunkKey>[sA],
        <HunkKey>[sB, sC3],
      ]);
      expect(block.foldParts, isEmpty, reason: 'the tied part holds a real change');

      final toggled = <HunkKey>[];
      final Finder tiedBox = find.byWidgetPredicate(
        (w) => w is ZsCheckbox && w.identifier == 'inspector-part-check' && w.label == 'Pick lines 8–10',
      );
      await tester.pumpWidget(wsView(exact: exact, ignoring: ignoringFile, picked: <HunkKey>{sB}, onPart: toggled.add));
      expect(find.text('2 parts'), findsNothing);
      expect(find.bySemanticsIdentifier('inspector-part-check'), findsNWidgets(2));
      final ZsCheckbox tiedMixed = tester.widget<ZsCheckbox>(tiedBox);
      expect(tiedMixed.value, isNull, reason: 'one of its two sections');
      await tester.tap(tiedBox);
      await tester.pump();
      expect(toggled, <HunkKey>[sC3], reason: 'mixed → all');

      toggled.clear();
      await tester.pumpWidget(wsView(exact: exact, ignoring: ignoringFile, onPart: toggled.add));
      final ZsCheckbox tiedNone = tester.widget<ZsCheckbox>(tiedBox);
      expect(tiedNone.value, isFalse);
      await tester.tap(tiedBox);
      await tester.pump();
      expect(toggled, <HunkKey>[sB, sC3], reason: 'none → all');
    });

    testWidgets('side by side with two parts: one gutter checkbox per part, Show adds none; a tap toggles its part', (
      tester,
    ) async {
      final toggled = <HunkKey>[];
      await tester.pumpWidget(
        wsView(exact: tiedExact, ignoring: tiedIgnoring, onPart: toggled.add, layout: DiffLayoutSetting.sideBySide),
      );
      final Finder partCheck = find.bySemanticsIdentifier('inspector-part-check');
      expect(find.text('2 parts'), findsNothing);
      expect(partCheck, findsOneWidget);
      expect(find.bySemanticsIdentifier('inspector-fold-check'), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('inspector-fold-show'));
      await tester.pump();
      expect(find.text('    x'), findsOneWidget, reason: 'the revealed pair, right cell');
      expect(partCheck, findsOneWidget, reason: 'its part has its box');
      await tester.tap(partCheck);
      await tester.pump();
      expect(toggled, <HunkKey>[sA]);
    });

    testWidgets('without picks (the operation view) gap rows have Show and no checkboxes', (tester) async {
      await tester.pumpWidget(wsView(exact: _textFieldFile(), ignoring: _textFieldIgnoring(), picks: false));
      expect(find.text('21 more lines with only whitespace changes'), findsOneWidget);
      expect(find.bySemanticsIdentifier('inspector-gap-show'), findsOneWidget);
      expect(find.bySemanticsIdentifier('inspector-hunk-check'), findsNothing);
      expect(find.bySemanticsIdentifier('inspector-fold-check'), findsNothing);
    });

    testWidgets('Story 10.40: unified, every pinned backing is opaque in both themes — a context and an added line, '
        'the no-newline row, the fold row', (tester) async {
      final Hunk lines = _hunk(<HunkLine>[_line('    1    1|x'), _line('+        2|{+end+}', newline: false)]);
      Iterable<double> alphas() => <double>[
        for (final Element pin in find.byKey(const ValueKey<String>('inspector-line-pin')).evaluate())
          (pin.widget as Container).color!.a,
      ];
      // The opaque backing would hide the row's hatch, so the fold row's pin paints it again.
      final Finder hatchedPins = find.descendant(
        of: find.byKey(const ValueKey<String>('inspector-line-pin')),
        matching: find.byWidgetPredicate(
          (widget) => widget is CustomPaint && widget.painter.runtimeType.toString() == '_FoldHatchPainter',
        ),
      );
      final Matcher allOpaque = everyElement(1.0);
      for (final ZsTheme theme in ZsTheme.values) {
        final appearance = ZsAppearance(theme: theme);
        await tester.pumpWidget(
          wsView(hunk: lines, whitespace: DiffWhitespaceSetting.showAll, picks: false, appearance: appearance),
        );
        expect(find.text(noNewlineMarker), findsOneWidget);
        expect(find.byKey(const ValueKey<String>('inspector-line-pin')), findsNWidgets(3));
        final Iterable<double> lineAlphas = alphas();
        expect(lineAlphas, allOpaque, reason: '${theme.name}: the lines');
        expect(hatchedPins, findsNothing, reason: '${theme.name}: lines have no hatch');
        await tester.pumpWidget(wsView(hunk: amount, ignoring: unchanged, appearance: appearance));
        expect(find.text('⋯ 1 line changed whitespace only'), findsOneWidget);
        final Iterable<double> foldAlphas = alphas();
        expect(foldAlphas, allOpaque, reason: '${theme.name}: the fold row');
        expect(hatchedPins, findsOneWidget, reason: '${theme.name}: the hatch runs under the fold row\'s pin too');
      }
    });

    testWidgets('Story 10.40: with a line menu, a right-click on a fold row or a no-newline row throws nothing and '
        'opens nothing', (tester) async {
      final lines = <int>[];
      List<ZsMenuEntry> menu(BuildContext context, int line) {
        lines.add(line);
        return const <ZsMenuEntry>[ZsMenuItem(label: 'Line row')];
      }

      Future<void> rightClick(Finder finder) async {
        await tester.tap(finder, buttons: kSecondaryButton);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull);
        expect(find.text('Line row'), findsNothing);
      }

      await tester.pumpWidget(wsView(hunk: amount, ignoring: unchanged, picks: false, lineMenu: menu));
      await rightClick(find.text('⋯ 1 line changed whitespace only'));
      final Hunk end = _hunk(<HunkLine>[_line('+        1|{+end+}', newline: false)]);
      await tester.pumpWidget(
        wsView(hunk: end, whitespace: DiffWhitespaceSetting.showAll, picks: false, lineMenu: menu),
      );
      await rightClick(find.text(noNewlineMarker));
      expect(lines, isEmpty);
    });

    test('Story 10.40: the options menu notes the repo config under the context rows when it sets them', () {
      final AppLocalizations strings = platformStrings();
      List<ZsMenuEntry> entries({required bool fromRepo}) => diffOptionsEntries(
        strings,
        whitespace: DiffWhitespaceSetting.showAll,
        onWhitespaceChanged: (_) {},
        contextLines: 7,
        onContextLinesChanged: (_) {},
        contextFromRepo: fromRepo,
      );
      const note = 'Set in this repository’s config, which wins';
      final List<ZsMenuEntry> repo = entries(fromRepo: true);
      final int at = repo.indexWhere((entry) => entry is ZsMenuNote && entry.label == note);
      expect(repo[at - 1], isA<ZsMenuItem>().having((item) => item.label, 'label', '20'), reason: 'under the rows');
      expect(repo[at + 1], isA<ZsMenuSeparator>());
      expect(
        entries(fromRepo: false).whereType<ZsMenuNote>().where((n) => n.label == note),
        isEmpty,
      );
    });

    testWidgets('a picked whitespace-only part shows its line, its row open and checked, without Hide; nothing is '
        'dimmed', (tester) async {
      for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
        await tester.pumpWidget(wsView(hunk: amount, ignoring: unchanged, picked: <HunkKey>{s}, layout: layout));
        expect(find.text('a  b'), findsWidgets, reason: layout.name);
        expect(find.text('1 line with only whitespace changes'), findsOneWidget, reason: layout.name);
        expect(find.text('⋯ 1 line changed whitespace only'), findsNothing, reason: layout.name);
        expect(find.bySemanticsIdentifier('inspector-gap-hide'), findsNothing, reason: layout.name);
        expect(find.bySemanticsLabel('Unpick these whitespace-only lines'), findsOneWidget, reason: layout.name);
        expect(anyDimmed(), isFalse, reason: layout.name);
      }
    });

    testWidgets('a file left with no block reads "Only whitespace changed in this file."', (tester) async {
      final Hunk hunk = _hunk(<HunkLine>[_line('-   2     |[-  y-]'), _line('+        2|{+y+}')]);
      final Finder onlyWhitespace = find.text('Only whitespace changed in this file.');
      await tester.pumpWidget(wsView(hunk: hunk, ignoring: ignoring(const <String>[]), picks: false));
      expect(onlyWhitespace, findsOneWidget);
      await tester.pumpWidget(wsView(hunk: hunk, picks: false, whitespace: DiffWhitespaceSetting.showAll));
      expect(onlyWhitespace, findsNothing);
      expect(find.text('  y'), findsOneWidget);
      expect(find.text('y'), findsOneWidget);
    });

    testWidgets('the options button: last in the bar, named by the mode and context, accent off the defaults; its '
        'rows call back', (tester) async {
      final whitespaces = <DiffWhitespaceSetting>[];
      final contexts = <int>[];
      final Finder button = find.bySemanticsIdentifier('inspector-diff-options');
      Color glyph() => tester
          .widget<ZanshinIcon>(
            find.descendant(
              of: find.byType(ZsMenuButton),
              matching: find.byWidgetPredicate((w) => w is ZanshinIcon && w.name == ZI.viewOptions),
            ),
          )
          .color!;
      await tester.pumpWidget(
        wsView(
          hunk: amount,
          whitespace: DiffWhitespaceSetting.showAll,
          onWhitespace: whitespaces.add,
          onContext: contexts.add,
        ),
      );
      expect(find.bySemanticsLabel('Diff options — Show all whitespace, 3 context lines'), findsOneWidget);
      expect(
        tester.getRect(button).right,
        greaterThan(tester.getRect(find.bySemanticsIdentifier('inspector-diff-layout')).right),
        reason: 'the last control',
      );
      final Color rest = glyph();
      expect(rest, isNot(ZsColors.night.accent));
      // The menu's entrance, a row's activation blink and its exit run on timers.
      Future<void> settle() async {
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }

      await tester.tap(button);
      await settle();
      expect(find.text('jj diff -w'), findsOneWidget);
      await tester.tap(find.text('Ignore all whitespace'));
      await settle();
      expect(whitespaces, <DiffWhitespaceSetting>[DiffWhitespaceSetting.ignoreAll]);
      await tester.tap(button);
      await settle();
      await tester.tap(find.text('10'));
      await settle();
      expect(contexts, <int>[10]);

      await tester.pumpWidget(wsView(hunk: amount, ignoring: unchanged, context: 5));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Diff options — Ignore all whitespace, 5 context lines'), findsOneWidget);
      expect(glyph(), ZsColors.night.accent);
      await tester.pumpWidget(wsView(hunk: amount, whitespace: DiffWhitespaceSetting.showAll, context: null));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Diff options — Show all whitespace, context lines unreadable'), findsOneWidget);
    });

    testWidgets('side by side with picks, a folded part carries its checkbox; a tap toggles its part', (tester) async {
      final toggled = <HunkKey>[];
      await tester.pumpWidget(
        wsView(hunk: amount, ignoring: unchanged, onPart: toggled.add, layout: DiffLayoutSetting.sideBySide),
      );
      expect(find.bySemanticsIdentifier('inspector-fold-check'), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('inspector-fold-check'));
      await tester.pump();
      expect(toggled, <HunkKey>[s]);
    });

    testWidgets('the options glyph is accent at show all with 5 context lines', (tester) async {
      await tester.pumpWidget(wsView(hunk: amount, whitespace: DiffWhitespaceSetting.showAll, context: 5));
      await tester.pumpAndSettle();
      final ZanshinIcon glyph = tester.widget(
        find.descendant(
          of: find.byType(ZsMenuButton),
          matching: find.byWidgetPredicate((w) => w is ZanshinIcon && w.name == ZI.viewOptions),
        ),
      );
      expect(glyph.color, ZsColors.night.accent);
    });

    testWidgets('an opened fold folds again when the mode changes', (tester) async {
      final Finder spacedLine = find.text('a  b');
      await tester.pumpWidget(wsView(hunk: amount, ignoring: unchanged, picks: false));
      await tester.tap(find.bySemanticsIdentifier('inspector-fold-show'));
      await tester.pump();
      expect(spacedLine, findsOneWidget);
      await tester.pumpWidget(
        wsView(
          hunk: amount,
          ignoring: unchanged,
          picks: false,
          whitespace: DiffWhitespaceSetting.ignoreChangesInAmount,
        ),
      );
      await tester.pump();
      expect(spacedLine, findsNothing);
      expect(find.text('⋯ 1 line changed whitespace only'), findsOneWidget);
    });

    testWidgets('side by side the options menu shows "Side by side" and a checkable "Scroll sides together" before '
        'the note; '
        'unified it shows neither', (tester) async {
      final toggled = <bool>[];
      final Finder button = find.bySemanticsIdentifier('inspector-diff-options');
      ZsMenuItem? scrollRow() => tester
          .widget<ZsMenuButton>(find.byType(ZsMenuButton))
          .entries
          .whereType<ZsMenuItem>()
          .where((item) => item.identifier == 'diff-options-scroll-together')
          .firstOrNull;
      Future<void> settle() async {
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }

      for (final together in const [true, false]) {
        await tester.pumpWidget(
          wsView(
            hunk: amount,
            whitespace: DiffWhitespaceSetting.showAll,
            layout: DiffLayoutSetting.sideBySide,
            scrollTogether: together,
            onScrollTogether: toggled.add,
          ),
        );
        await tester.tap(button);
        await settle();
        expect(find.text(ZsType.caps('Side by side')), findsOneWidget, reason: 'together: $together');
        expect(find.text('Scroll sides together'), findsOneWidget, reason: 'together: $together');
        expect(scrollRow()?.checked, together);
        final List<ZsMenuEntry> entries = tester.widget<ZsMenuButton>(find.byType(ZsMenuButton)).entries;
        final int row = entries.indexOf(scrollRow()!);
        expect(
          row,
          greaterThan(
            entries.lastIndexWhere(
              (entry) => entry is ZsMenuItem && (entry.identifier ?? '').startsWith('diff-options-context-'),
            ),
          ),
          reason: 'after the Context lines rows',
        );
        expect(entries.last, isA<ZsMenuNote>());
        expect(row, lessThan(entries.length - 1), reason: 'before the note');
        await tester.tap(find.text('Scroll sides together'));
        await settle();
        expect(toggled.last, !together);
      }
      expect(toggled, <bool>[false, true]);

      await tester.pumpWidget(
        wsView(hunk: amount, whitespace: DiffWhitespaceSetting.showAll, onScrollTogether: toggled.add),
      );
      await tester.tap(button);
      await settle();
      expect(find.text(ZsType.caps('Side by side')), findsNothing, reason: 'unified');
      expect(find.text('Scroll sides together'), findsNothing, reason: 'unified');
      expect(scrollRow(), isNull);

      // Without the callback (the operation view's description) side by side has no row either.
      await tester.pumpWidget(
        wsView(hunk: amount, whitespace: DiffWhitespaceSetting.showAll, layout: DiffLayoutSetting.sideBySide),
      );
      expect(scrollRow(), isNull);
    });

    testWidgets('without onWhitespaceChanged there is no options menu', (tester) async {
      await tester.pumpWidget(view(_file(hunks: <Hunk>[amount])));
      expect(find.bySemanticsIdentifier('inspector-diff-options'), findsNothing);
    });
  });

  testWidgets('without onViewedChanged there is no Viewed toggle and a viewed file does not fold (Story 10.29)', (
    tester,
  ) async {
    Finder node(String identifier) => find.bySemanticsIdentifier(identifier);
    final Finder viewedToggle = node('inspector-viewed');
    await tester.pumpWidget(view(_file()));
    expect(viewedToggle, findsOneWidget);
    await tester.pumpWidget(
      shellHost(
        SizedBox(
          width: 420,
          child: InspectorDiffView(
            path: 'src/main.rs',
            diff: _file(
              hunks: <Hunk>[
                _hunk(<HunkLine>[_line('+        1|{+x+}')]),
              ],
            ),
            error: null,
            viewed: true,
            layout: DiffLayoutSetting.unified,
            onLayoutChanged: (_) {},
          ),
        ),
      ),
    );
    expect(viewedToggle, findsNothing);
    expect(node('inspector-diff-folded'), findsNothing);
    expect(find.text('x'), findsOneWidget);
  });

  test('Story 10.39: a line\'s new-side number; a removed line takes where it stood', () {
    Hunk of(List<HunkLine> lines) => Hunk(
      before: (start: 39, end: 42),
      after: (start: 39, end: 41),
      symbol: null,
      sections: const <HunkKey>[],
      removed: 0,
      added: 0,
      lines: lines,
    );
    const context = HunkLine(kind: HunkLineKind.context, text: 'a\n', left: 40, right: 40);
    const removed = HunkLine(kind: HunkLineKind.removed, text: 'b\n', left: 41);
    const next = HunkLine(kind: HunkLineKind.context, text: 'c\n', left: 42, right: 41);
    expect(diffNewLineAt(of(const <HunkLine>[context, removed, next]), 1), 41, reason: 'the next line\'s');
    expect(diffNewLineAt(of(const <HunkLine>[context, removed]), 1), 41, reason: 'after the last: last new + 1');
    expect(diffNewLineAt(of(const <HunkLine>[removed]), 0), 40, reason: "no new line: the hunk's new start");
    expect(diffNewLineAt(of(const <HunkLine>[context, removed, next]), 0), 40);
    // A rebuilt side-by-side cell finds its line by its left number.
    const cell = HunkLine(kind: HunkLineKind.removed, text: 'b', left: 41);
    expect(diffNewLineOf(of(const <HunkLine>[context, removed, next]), cell), 41);
  });

  group('Story 10.52: the selection follows the pointer; both layouts scroll sideways', () {
    /// A new file of [count] lines `line 1` … `line count`.
    FileDiff newFile(int count) => _file(
      hunks: <Hunk>[
        _hunk(<HunkLine>[
          for (var n = 1; n <= count; n++) _line('+     ${'$n'.padLeft(4)}|line $n'),
        ]),
      ],
    );

    ScrollController verticalOf(WidgetTester tester) =>
        tester.widget<ZsScrollArea>(find.byType(ZsScrollArea)).controller!;
    ScrollController horizontalOf(WidgetTester tester) =>
        tester.widget<ZsScrollArea>(find.byType(ZsScrollArea)).horizontalController!;

    Future<void> drag(WidgetTester tester, Offset from, Offset to) async {
      final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await tester.pump();
      for (var i = 1; i <= 10; i++) {
        await mouse.moveTo(Offset.lerp(from, to, i / 10)!);
        await tester.pump();
      }
      await mouse.up();
      await tester.pump();
    }

    Future<void> click(WidgetTester tester, Offset at, int times) async {
      for (var i = 0; i < times; i++) {
        final TestGesture mouse = await tester.startGesture(at, kind: PointerDeviceKind.mouse);
        await mouse.up();
        await mouse.removePointer();
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<String?> copy(WidgetTester tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      return copied;
    }

    List<int> numbers(String text) => <int>[for (final m in RegExp(r'line (\d+)').allMatches(text)) int.parse(m[1]!)];

    testWidgets(
      'a selection made side by side is gone after a switch to unified, and a copy then gives nothing; the other way too',
      (tester) async {
        // Side by side, each old line stands left of its new line.
        final FileDiff diff = _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[
              for (var n = 1; n <= 4; n++) _line('-   $n     |line $n'),
              for (var n = 1; n <= 4; n++) _line('+        $n|line $n c'),
            ]),
          ],
        );
        for (final (DiffLayoutSetting from, DiffLayoutSetting to) in const [
          (DiffLayoutSetting.sideBySide, DiffLayoutSetting.unified),
          (DiffLayoutSetting.unified, DiffLayoutSetting.sideBySide),
        ]) {
          await tester.pumpWidget(_ZoomedDiff(diff: diff, layout: from));
          await drag(
            tester,
            tester.getCenter(find.text('line 2')),
            tester.getRect(find.text('line 4')).centerRight + const Offset(20, 0),
          );
          // A rebuild in the same layout keeps the selection.
          await tester.pumpWidget(_ZoomedDiff(diff: diff, layout: from));
          await tester.pump();
          expect(await copy(tester), endsWith('line 3\nline 4'), reason: 'the selection in $from');
          await tester.pumpWidget(_ZoomedDiff(diff: diff, layout: to));
          // The other layout's lines register after the frame that builds them, and the frame after takes the edges
          // over.
          await tester.pump();
          final Iterable<RenderParagraph> paragraphs = tester.renderObjectList<RenderParagraph>(find.byType(RichText));
          expect(
            paragraphs.where((p) => p.selections.any((s) => !s.isCollapsed)).map((p) => p.text.toPlainText()),
            isEmpty,
            reason: 'switched from $from',
          );
          expect(await copy(tester), isNull, reason: 'switched from $from');
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'at every zoom step, scrolled 620 down, a drag from line 38 to line 46 copies exactly lines 38-46 (both layouts)',
      (tester) async {
        for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
          for (final zoom in const <double>[0.9, 1, 1.1, 1.25, 1.5]) {
            await tester.pumpWidget(_ZoomedDiff(diff: newFile(80), layout: layout, zoom: zoom));
            // Lines 38 to 46 in view.
            verticalOf(tester).jumpTo(620);
            await tester.pump();
            final Rect first = tester.getRect(find.text('line 38'));
            final Rect last = tester.getRect(find.text('line 46'));
            await drag(tester, first.centerLeft + const Offset(1, 0), last.centerRight + const Offset(20, 0));
            final String copied = (await copy(tester)) ?? '';
            final reason = '$layout at $zoom: "$copied"';
            expect(numbers(copied), <int>[for (var n = 38; n <= 46; n++) n], reason: reason);
            expect(copied, startsWith('line 38'), reason: reason);
            expect(copied, endsWith('line 46'), reason: reason);
            await tester.pumpWidget(const SizedBox.shrink());
          }
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'at 110 %, scrolled down and sideways, a drag from "line 38" to "line 46" copies exactly that text (both layouts)',
      (tester) async {
        // Each line: 5 dots, `line n`, 80 dots, so it scrolls sideways in both layouts.
        String text(int n) => '${'.' * 5}line $n${'.' * 80}';
        final FileDiff long = _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[
              for (var n = 1; n <= 80; n++) _line('+     ${'$n'.padLeft(4)}|${text(n)}'),
            ]),
          ],
        );
        // The global left edge of [line]'s character at [index], its right edge, and its row's middle.
        ({double left, double right, double middle}) glyph(int line, int index) {
          final RenderParagraph paragraph = tester.renderObject(
            find.descendant(of: find.text(text(line)), matching: find.byType(RichText)),
          );
          final TextBox box = paragraph
              .getBoxesForSelection(TextSelection(baseOffset: index, extentOffset: index + 1))
              .single;
          final double middle = (box.top + box.bottom) / 2;
          return (
            left: paragraph.localToGlobal(Offset(box.left, middle)).dx,
            right: paragraph.localToGlobal(Offset(box.right, middle)).dx,
            middle: paragraph.localToGlobal(Offset(box.left, middle)).dy,
          );
        }

        final String expected = <String>[
          text(38).substring(5),
          for (var n = 39; n <= 45; n++) text(n),
          text(46).substring(0, 12),
        ].join('\n');
        for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
          await tester.pumpWidget(_ZoomedDiff(diff: long, layout: layout, zoom: 1.1));
          verticalOf(tester).jumpTo(620);
          final ScrollController horizontal = horizontalOf(tester);
          expect(horizontal.position.maxScrollExtent, greaterThan(60), reason: '$layout');
          horizontal.jumpTo(20);
          await tester.pump();
          final ({double left, double right, double middle}) start = glyph(38, 5);
          final ({double left, double right, double middle}) end = glyph(46, 11);
          final Rect body = tester.getRect(find.byType(ZsScrollArea));
          expect(body.contains(Offset(end.right, end.middle)), isTrue, reason: '$layout: the drag stays in view');
          await drag(tester, Offset(start.left + 1, start.middle), Offset(end.right - 1, end.middle));
          final String copied = (await copy(tester)) ?? '';
          expect(copied, expected, reason: '$layout');
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'scrolled sideways, a drag from the blank before a line\'s text starts at the first character shown (both layouts)',
      (tester) async {
        const letters = 'abcdefghijklmnopqrstuvwxyz0123456789';
        final text = '$letters${'.' * 80}';
        // Side by side, besides the blank, the cell's padding left of the number; in both layouts a conflict header,
        // whose padding is its blank.
        for (final (DiffLayoutSetting layout, String kind, bool padding) in const [
          (DiffLayoutSetting.unified, ' ', false),
          (DiffLayoutSetting.unified, '#', false),
          (DiffLayoutSetting.sideBySide, ' ', false),
          (DiffLayoutSetting.sideBySide, ' ', true),
          (DiffLayoutSetting.sideBySide, '#', false),
        ]) {
          final FileDiff diff = _file(
            hunks: <Hunk>[
              _hunk(<HunkLine>[_line('$kind   1    1|$text')]),
            ],
          );
          await tester.pumpWidget(_ZoomedDiff(diff: diff, layout: layout));
          // Side by side, the left cell's text.
          final Finder line = find.text(text).first;
          final RenderParagraph paragraph = tester.renderObject(
            find.descendant(of: line, matching: find.byType(RichText)),
          );
          Rect glyph(int index) {
            final TextBox box = paragraph
                .getBoxesForSelection(TextSelection(baseOffset: index, extentOffset: index + 1))
                .single;
            return Rect.fromPoints(
              paragraph.localToGlobal(Offset(box.left, box.top)),
              paragraph.localToGlobal(Offset(box.right, box.bottom)),
            );
          }

          // Four characters scroll out of view; the fifth starts where the text is shown.
          horizontalOf(tester).jumpTo(glyph(4).left - glyph(0).left);
          await tester.pump();
          // Unified, a line's text shows right of its numbers; a header has none.
          final double shown = layout == DiffLayoutSetting.unified && kind != '#'
              ? tester
                    .getRect(
                      find.descendant(
                        of: _rowOf(text, layout),
                        matching: find.byKey(const ValueKey<String>('inspector-line-pin')),
                      ),
                    )
                    .right
              : tester.getRect(find.ancestor(of: line, matching: find.byType(ClipRect)).first).left;
          expect(glyph(4).left, closeTo(shown, .01), reason: '$layout: the fifth character is the first one shown');
          final double middle = glyph(4).center.dy;
          // 7 px left of the text: in the 8 px blank, over the hidden fourth character's right half. The cell's
          // padding: 4 px left of the number.
          final double start = padding
              ? tester.getRect(find.ancestor(of: line, matching: find.byType(Row)).first).left - 4
              : shown - 7;
          await drag(tester, Offset(start, middle), Offset(glyph(10).right - 1, middle));
          expect(
            await copy(tester),
            letters.substring(4, 11),
            reason: '$layout, kind "$kind", from the padding: $padding',
          );
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    group('scrolled sideways, the selection holds no hidden character', () {
      const letters = 'abcdefghijklmnopqrstuvwxyz0123456789';
      final text = '$letters${'.' * 80}';
      final FileDiff diff = _file(
        hunks: <Hunk>[
          _hunk(<HunkLine>[_line('    1    1|$text')]),
        ],
      );

      /// [line]'s character at [index], in global coordinates.
      Rect glyphOf(WidgetTester tester, Finder line, int index) {
        final RenderParagraph paragraph = tester.renderObject(
          find.descendant(of: line, matching: find.byType(RichText)),
        );
        final TextBox box = paragraph
            .getBoxesForSelection(TextSelection(baseOffset: index, extentOffset: index + 1))
            .single;
        return Rect.fromPoints(
          paragraph.localToGlobal(Offset(box.left, box.top)),
          paragraph.localToGlobal(Offset(box.right, box.bottom)),
        );
      }

      /// Shows a line of [content] (default [text]) in [layout] with four characters scrolled out of view; the left edge
      /// of the text shown, the line's (side by side the left cell's) text, and its row's middle.
      Future<({double shown, Finder line, double middle})> scrolledFour(
        WidgetTester tester,
        DiffLayoutSetting layout, [
        String? content,
      ]) async {
        final String shownText = content ?? text;
        await tester.pumpWidget(
          _ZoomedDiff(
            diff: content == null
                ? diff
                : _file(
                    hunks: <Hunk>[
                      _hunk(<HunkLine>[_line('    1    1|$content')]),
                    ],
                  ),
            layout: layout,
          ),
        );
        final Finder line = find.text(shownText).first;
        horizontalOf(tester).jumpTo(glyphOf(tester, line, 4).left - glyphOf(tester, line, 0).left);
        await tester.pump();
        final double shown = layout == DiffLayoutSetting.unified
            ? tester
                  .getRect(
                    find.descendant(
                      of: _rowOf(shownText, layout),
                      matching: find.byKey(const ValueKey<String>('inspector-line-pin')),
                    ),
                  )
                  .right
            : tester.getRect(find.ancestor(of: line, matching: find.byType(ClipRect)).first).left;
        expect(glyphOf(tester, line, 4).left, closeTo(shown, .01), reason: '$layout: the fifth character shows first');
        return (shown: shown, line: line, middle: glyphOf(tester, line, 4).center.dy);
      }

      testWidgets(
        'a drag that ends on a line\'s numbers or left of its slot\'s clip ends at the first character shown',
        (tester) async {
          // Unified, the end on the numbers; side by side, in the blank before the text and in the cell's padding.
          for (final (DiffLayoutSetting layout, bool padding) in const [
            (DiffLayoutSetting.unified, false),
            (DiffLayoutSetting.sideBySide, false),
            (DiffLayoutSetting.sideBySide, true),
          ]) {
            final ({double shown, Finder line, double middle}) at = await scrolledFour(tester, layout);
            final Finder line = at.line;
            final double end = switch ((layout, padding)) {
              (DiffLayoutSetting.unified, _) =>
                tester
                    .getCenter(
                      find.descendant(
                        of: _rowOf(text, layout),
                        matching: find.byKey(const ValueKey<String>('inspector-line-pin')),
                      ),
                    )
                    .dx,
              (_, true) => tester.getRect(find.ancestor(of: line, matching: find.byType(Row)).first).left - 4,
              _ => at.shown - 7,
            };
            await drag(tester, Offset(glyphOf(tester, line, 10).right - 1, at.middle), Offset(end, at.middle));
            expect(await copy(tester), letters.substring(4, 11), reason: '$layout, to the padding: $padding');
            await tester.pumpWidget(const SizedBox.shrink());
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a drag from or to a line\'s right padding, or a double click there, stops at the last character shown '
        '(unified, a line and a conflict header, and both side-by-side cells)',
        (tester) async {
          // The right cell's line is new, beside a short old line: a long left line would run on under the right cell.
          final FileDiff changed = _file(
            hunks: <Hunk>[
              _hunk(<HunkLine>[_line('-   1     |x'), _line('+        1|$text')]),
            ],
          );
          // Unified the slot is wider than a cell: a longer first word still runs on past its clip.
          final unifiedText = '${letters * 3}${'.' * 80}';
          for (final (DiffLayoutSetting layout, String kind, bool left) in const [
            (DiffLayoutSetting.unified, ' ', true),
            (DiffLayoutSetting.unified, '#', true),
            (DiffLayoutSetting.sideBySide, ' ', true),
            (DiffLayoutSetting.sideBySide, ' ', false),
          ]) {
            final unified = layout == DiffLayoutSetting.unified;
            final content = unified ? unifiedText : text;
            final FileDiff shownDiff = unified
                ? _file(
                    hunks: <Hunk>[
                      _hunk(<HunkLine>[_line('$kind   1    1|$content')]),
                    ],
                  )
                : left
                ? diff
                : changed;
            final reason = '$layout, kind "$kind", left: $left';
            await tester.pumpWidget(_ZoomedDiff(diff: shownDiff, layout: layout));
            final Finder line = find.text(content).first;
            final double clip = tester.getRect(find.ancestor(of: line, matching: find.byType(ClipRect)).first).right;
            // The first character that runs past the clip; scrolled so it is the last one shown, wholly. The next one
            // is wholly hidden, and its right edge is the boundary nearest a press 7 px into the padding.
            final int last = List<int>.generate(content.length, (i) => i).firstWhere(
              (i) => glyphOf(tester, line, i).right > clip,
            );
            horizontalOf(tester).jumpTo(glyphOf(tester, line, last).right - clip);
            await tester.pump();
            expect(glyphOf(tester, line, last).right, closeTo(clip, .01), reason: reason);
            final double middle = glyphOf(tester, line, last).center.dy;
            final padding = Offset(clip + 7, middle);
            final shown = Offset(glyphOf(tester, line, last - 6).left + 1, middle);
            await drag(tester, padding, shown);
            expect(await copy(tester), content.substring(last - 6, last + 1), reason: 'from the padding, $reason');
            await tester.pump(const Duration(seconds: 1));
            await drag(tester, shown, padding);
            expect(await copy(tester), content.substring(last - 6, last + 1), reason: 'to the padding, $reason');
            await tester.pump(const Duration(seconds: 1));
            // The word `abc…789` runs on past the clip; its first character is partly shown at the left.
            await click(tester, padding, 2);
            expect(await copy(tester), content.substring(0, last + 1), reason: 'double click, $reason');
            await tester.pumpWidget(const SizedBox.shrink());
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'side by side, a drag from a cell\'s right padding beside text in the other cell selects from its last character '
        'shown, with and without the part gutter, the sides together or apart',
        (tester) async {
          // A changed line, long on both sides: the hunk has a part, so picks show the part gutter.
          final FileDiff changed = _file(
            hunks: <Hunk>[
              Hunk(
                before: (start: 0, end: 1),
                after: (start: 0, end: 1),
                symbol: null,
                sections: const [HunkKey(oldStart: 0, oldCount: 1, newStart: 0, newCount: 1)],
                removed: 1,
                added: 1,
                lines: <HunkLine>[_line('-   1     |$text'), _line('+        1|$text')],
              ),
            ],
          );
          for (final gutter in const [false, true]) {
            for (final together in const [true, false]) {
              for (final left in const [true, false]) {
                final reason = 'gutter: $gutter, together: $together, left: $left';
                await tester.pumpWidget(
                  _ZoomedDiff(
                    diff: changed,
                    layout: DiffLayoutSetting.sideBySide,
                    scrollTogether: together,
                    partPicked: gutter ? (_) => false : null,
                  ),
                );
                final Finder line = left ? find.text(text).first : find.text(text).last;
                final double clip = tester
                    .getRect(find.ancestor(of: line, matching: find.byType(ClipRect)).first)
                    .right;
                final ZsScrollArea area = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea));
                final ScrollController scroll = left
                    ? area.horizontalController!
                    : (area.trailingHorizontalController ?? area.horizontalController!);
                // Scrolled so the first character past the clip is the last one shown, wholly.
                final int last = List<int>.generate(text.length, (i) => i).firstWhere(
                  (i) => glyphOf(tester, line, i).right > clip,
                );
                scroll.jumpTo(glyphOf(tester, line, last).right - clip);
                await tester.pump();
                expect(glyphOf(tester, line, last).right, closeTo(clip, .01), reason: reason);
                expect(find.text(text), findsNWidgets(2), reason: '$reason: both cells hold the long line');
                final double leftClip = tester
                    .getRect(find.ancestor(of: find.text(text).first, matching: find.byType(ClipRect)).first)
                    .right;
                expect(
                  leftClip > tester.getRect(find.byType(DiffSelectionContent)).center.dx,
                  gutter,
                  reason: '$reason: the gutter moves the left cell\'s padding past the middle',
                );
                final double middle = glyphOf(tester, line, last).center.dy;
                await drag(tester, Offset(clip + 7, middle), Offset(glyphOf(tester, line, last - 6).left + 1, middle));
                final RenderParagraph paragraph = tester.renderObject(
                  find.descendant(of: line, matching: find.byType(RichText)),
                );
                expect(paragraph.selectionColor?.a ?? 0, greaterThan(0), reason: '$reason: the selection shows');
                expect(await copy(tester), text.substring(last - 6, last + 1), reason: reason);
                await tester.pumpWidget(const SizedBox.shrink());
              }
            }
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'side by side with the sides apart, a selection from left text right of the middle keeps its characters after '
        'the right side scrolled: in the left cell beside the part gutter, and in a conflict header',
        (tester) async {
          for (final header in const [false, true]) {
            // A changed line, long on both sides: the hunk has a part, so picks show the part gutter. Or a long conflict
            // header, whose one cell spans both sides and follows the left side's scroll.
            FileDiff changed({bool more = false}) => _file(
              hunks: <Hunk>[
                Hunk(
                  before: (start: 0, end: 1),
                  after: (start: 0, end: 1),
                  symbol: null,
                  sections: const [HunkKey(oldStart: 0, oldCount: 1, newStart: 0, newCount: 1)],
                  removed: 1,
                  added: 1,
                  lines: <HunkLine>[
                    if (header) _line('#         |$text'),
                    _line('-   1     |${header ? 'a' : text}'),
                    _line('+        1|$text'),
                    if (more) _line('    2    2|more'),
                  ],
                ),
              ],
            );
            Widget shown(FileDiff diff) => _ZoomedDiff(
              diff: diff,
              layout: DiffLayoutSetting.sideBySide,
              scrollTogether: false,
              partPicked: header ? null : (_) => false,
            );
            await tester.pumpWidget(shown(changed()));
            final Finder line = find.text(text).first;
            final RenderParagraph paragraph = tester.renderObject(
              find.descendant(of: line, matching: find.byType(RichText)),
            );
            final double clip = tester.getRect(find.ancestor(of: line, matching: find.byType(ClipRect)).first).right;
            final double middle = tester.getRect(find.byType(DiffSelectionContent)).center.dx;
            expect(clip, greaterThan(middle + 2), reason: 'header: $header: the left text shows past the middle');
            final double y = glyphOf(tester, line, 0).center.dy;
            final at = Offset(middle + 1, y);
            await drag(tester, at, Offset(glyphOf(tester, line, 10).left + 1, y));
            final int end = paragraph.getPositionForOffset(paragraph.globalToLocal(at)).offset;
            expect(await copy(tester), text.substring(10, end), reason: 'header: $header');
            final ZsScrollArea area = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea));
            area.trailingHorizontalController!.jumpTo(40);
            await tester.pump();
            // A reload that adds a line puts the selection back by its characters.
            await tester.pumpWidget(shown(changed(more: true)));
            await tester.pumpAndSettle();
            expect(
              await copy(tester),
              text.substring(10, end),
              reason: 'header: $header: after the right side scrolled',
            );
            // A drag that starts late sends its press again: the right side's scroll did not move the character pressed.
            area.trailingHorizontalController!.jumpTo(0);
            await tester.pump();
            final TestGesture mouse = await tester.startGesture(at, kind: PointerDeviceKind.mouse);
            await tester.pump();
            area.trailingHorizontalController!.jumpTo(40);
            await tester.pump();
            for (final offset in const [20, 15, 10]) {
              await mouse.moveTo(Offset(glyphOf(tester, line, offset).left + 1, y));
              await tester.pump();
            }
            await mouse.up();
            await mouse.removePointer();
            await tester.pump();
            expect(
              await copy(tester),
              text.substring(10, end),
              reason: 'header: $header: pressed before the right side scrolled',
            );
            await tester.pumpWidget(const SizedBox.shrink());
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'scrolled sideways, the pointer is the text pointer from the blank after the number to the cell\'s right edge, '
        'right of a short line\'s end too, and the arrow over the number, both layouts, the sides together or apart',
        (tester) async {
          const short = 'short';
          const header = '<<<<<<< conflict';
          // A long context line, a conflict header, and a short changed line, whose part shows the grip and gutter.
          final FileDiff lines = _file(
            hunks: <Hunk>[
              Hunk(
                before: (start: 0, end: 2),
                after: (start: 0, end: 2),
                symbol: null,
                sections: const [HunkKey(oldStart: 1, oldCount: 1, newStart: 1, newCount: 1)],
                removed: 1,
                added: 1,
                lines: <HunkLine>[
                  _line('    1    1|$text'),
                  _line('#         |$header'),
                  _line('-   2     |$short'),
                  _line('+        2|$short'),
                ],
              ),
            ],
          );
          final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse, pointer: 1);
          await mouse.addPointer(location: Offset.zero);
          addTearDown(mouse.removePointer);
          Future<MouseCursor?> cursorAt(Offset at) async {
            await mouse.moveTo(at);
            await tester.pump();
            return RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1);
          }

          // Every case runs, so the failure names all of them.
          final failures = <String>[];
          for (final (DiffLayoutSetting layout, bool together, bool gutter) in const [
            (DiffLayoutSetting.unified, true, false),
            (DiffLayoutSetting.unified, true, true),
            (DiffLayoutSetting.sideBySide, true, false),
            (DiffLayoutSetting.sideBySide, true, true),
            (DiffLayoutSetting.sideBySide, false, false),
            (DiffLayoutSetting.sideBySide, false, true),
          ]) {
            await tester.pumpWidget(
              _ZoomedDiff(
                diff: lines,
                layout: layout,
                scrollTogether: together,
                partPicked: gutter ? (_) => false : null,
              ),
            );
            expect(
              find.byKey(const ValueKey<String>('inspector-grip-handle')),
              gutter ? findsWidgets : findsNothing,
              reason: '$layout, gutter: $gutter',
            );
            final ZsScrollArea area = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea));
            // Past the short line's end, so its cells show no text; then to the end, which shows the rows' right padding.
            for (final end in const [false, true]) {
              for (final scroll in <ScrollController>[
                area.horizontalController!,
                ?area.trailingHorizontalController,
              ]) {
                scroll.jumpTo(end ? scroll.position.maxScrollExtent : 100);
              }
              await tester.pump();
              final Rect areaRect = tester.getRect(find.byType(ZsScrollArea));
              for (final (String content, String? number) in <(String, String?)>[
                (text, '1'),
                (header, null),
                (short, '2'),
              ]) {
                final Finder shown = find.text(content);
                // A header shows once; the context line unified once, side by side in both cells; the changed line in a
                // row or a cell per side.
                final expected = number == null || (content == text && layout == DiffLayoutSetting.unified) ? 1 : 2;
                expect(shown, findsNWidgets(expected), reason: '$layout, $content');
                for (var cell = 0; cell < shown.evaluate().length; cell++) {
                  final reason = '$layout, together: $together, gutter: $gutter, end: $end, $content, cell $cell';
                  final double middle = tester.getCenter(shown.at(cell)).dy;
                  // The text area: from the blank after the number (a header has none) to the cell's right edge, its
                  // padding included; before it the lead: the grip, the gutter, the padding and the number.
                  final ({double lead, double from, double to, Finder? numbers}) span;
                  if (layout == DiffLayoutSetting.unified && number == null) {
                    final Rect row = tester.getRect(
                      find.ancestor(of: shown.at(cell), matching: find.byType(Container)).first,
                    );
                    final double left = math.max(row.left, areaRect.left);
                    span = (lead: left, from: left, to: math.min(row.right, areaRect.right), numbers: null);
                  } else if (layout == DiffLayoutSetting.unified) {
                    final Finder row = find.ancestor(of: shown.at(cell), matching: find.byType(Stack)).first;
                    final Finder pin = find.descendant(
                      of: row,
                      matching: find.byKey(const ValueKey<String>('inspector-line-pin')),
                    );
                    span = (
                      lead: tester.getRect(pin).left,
                      from: tester.getRect(pin).right - 8,
                      to: math.min(tester.getRect(row).right, areaRect.right),
                      numbers: pin,
                    );
                  } else {
                    final Finder lead = find.ancestor(of: shown.at(cell), matching: find.byType(DiffTextLead)).first;
                    final Rect clip = tester.getRect(
                      find.ancestor(of: shown.at(cell), matching: find.byType(ClipRect)).first,
                    );
                    final Rect row = tester.getRect(
                      find.ancestor(of: shown.at(cell), matching: find.byType(IntrinsicHeight)).first,
                    );
                    span = (
                      lead: cell == 0 ? math.max(row.left, areaRect.left) : tester.getRect(lead).left,
                      from: number == null ? tester.getRect(lead).left : clip.left - 8,
                      to: clip.right + 8,
                      numbers: lead,
                    );
                  }
                  final arrows = <double>[];
                  for (double x = span.from + .5; x < span.to; x += 6) {
                    if (await cursorAt(Offset(x, middle)) != SystemMouseCursors.text) {
                      arrows.add(x - span.from);
                    }
                  }
                  if (await cursorAt(Offset(span.to - .5, middle)) != SystemMouseCursors.text) {
                    arrows.add(span.to - .5 - span.from);
                  }
                  if (arrows.isNotEmpty) {
                    failures.add('$reason: no text pointer this far into the text area: $arrows');
                  }
                  final texts = <double>[];
                  for (double x = span.lead + .5; x < span.from; x += 3) {
                    if (await cursorAt(Offset(x, middle)) == SystemMouseCursors.text) {
                      texts.add(x - span.lead);
                    }
                  }
                  if (texts.isNotEmpty) {
                    failures.add('$reason: the text pointer this far into the lead: $texts');
                  }
                  if ((span.numbers, number) case (final Finder numbers, final String number)) {
                    final Offset numberAt = tester.getCenter(
                      find.descendant(of: numbers, matching: find.text(number)).first,
                    );
                    final MouseCursor? overNumber = await cursorAt(numberAt);
                    if (overNumber != SystemMouseCursors.basic) {
                      failures.add('$reason: over the number $overNumber');
                    }
                  }
                  // The left cell's right border is the divider between the sides.
                  if (layout == DiffLayoutSetting.sideBySide && cell == 0) {
                    final MouseCursor? overDivider = await cursorAt(Offset(span.to + .5, middle));
                    if (overDivider != SystemMouseCursors.basic) {
                      failures.add('$reason: over the divider $overDivider');
                    }
                  }
                }
              }
            }
            await tester.pumpWidget(const SizedBox.shrink());
          }
          expect(failures, isEmpty);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'scrolled sideways, a point anywhere in a line\'s text slot hits its text: unified, and side by side in each '
        'cell, the sides together or apart',
        (tester) async {
          // The hit sampling of every cell runs, so the failure names all misses.
          final failures = <String>[];
          for (final (DiffLayoutSetting layout, bool together) in const [
            (DiffLayoutSetting.unified, true),
            (DiffLayoutSetting.sideBySide, true),
            (DiffLayoutSetting.sideBySide, false),
          ]) {
            await tester.pumpWidget(_ZoomedDiff(diff: diff, layout: layout, scrollTogether: together));
            final ZsScrollArea area = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea));
            for (final scroll in <ScrollController>[area.horizontalController!, ?area.trailingHorizontalController]) {
              scroll.jumpTo(100);
            }
            await tester.pump();
            final Finder shown = find.text(text);
            // Unified the line shows once, side by side in both cells.
            final cells = layout == DiffLayoutSetting.unified ? 1 : 2;
            expect(shown, findsNWidgets(cells), reason: '$layout, together: $together');
            for (var cell = 0; cell < cells; cell++) {
              final reason = '$layout, together: $together, cell $cell';
              final RenderParagraph paragraph = tester.renderObject(
                find.descendant(of: shown.at(cell), matching: find.byType(RichText)),
              );
              final Rect slot = tester.getRect(
                find.ancestor(of: shown.at(cell), matching: find.byType(ClipRect)).first,
              );
              final Rect painted = paragraph.localToGlobal(Offset.zero) & paragraph.size;
              expect(
                painted.left < slot.left && painted.right > slot.right,
                isTrue,
                reason: '$reason: the text fills it',
              );
              final misses = <double>[];
              for (double x = slot.left + .5; x < slot.right; x += 3) {
                final HitTestResult result = tester.hitTestOnBinding(Offset(x, slot.center.dy));
                if (!result.path.any((entry) => identical(entry.target, paragraph))) {
                  misses.add(x - slot.left);
                }
              }
              if (misses.isNotEmpty) {
                failures.add('$reason: the text is not hit this far into its slot: $misses');
              }
            }
            await tester.pumpWidget(const SizedBox.shrink());
          }
          expect(failures, isEmpty);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a double click in the blank before a line\'s text selects the shown part of the first word shown',
        (tester) async {
          for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
            final ({double shown, Finder line, double middle}) at = await scrolledFour(tester, layout);
            await click(tester, Offset(at.shown - 7, at.middle), 2);
            expect(await copy(tester), letters.substring(4), reason: '$layout');
            await tester.pumpWidget(const SizedBox.shrink());
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a double click on a shown word, dragged into the blank before the text, stops at the first character shown',
        (tester) async {
          // `abcdefgh` runs on past the slot's clip, behind the numbers or the blank; the drag goes by word from `ijkl`.
          final content = 'abcdefgh ijkl${'.' * 120}';
          for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
            final ({double shown, Finder line, double middle}) at = await scrolledFour(tester, layout, content);
            final Offset word = glyphOf(tester, at.line, 10).center;
            await click(tester, word, 1);
            await drag(tester, word, Offset(at.shown - 7, at.middle));
            expect(await copy(tester), content.substring(4, 13), reason: '$layout');
            await tester.pumpWidget(const SizedBox.shrink());
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'side by side, a drag in the right cell\'s text selects it, not the long left line that runs on under it',
        (tester) async {
          final ({double shown, Finder line, double middle}) at = await scrolledFour(
            tester,
            DiffLayoutSetting.sideBySide,
          );
          final Finder right = find.text(text).last;
          final from = Offset(glyphOf(tester, right, 5).left + 1, at.middle);
          final to = Offset(glyphOf(tester, right, 10).right - 1, at.middle);
          expect(
            glyphOf(tester, at.line, text.length - 1).right,
            greaterThan(to.dx),
            reason: 'the left line runs on under the right cell\'s text',
          );
          final RenderParagraph left = tester.renderObject(
            find.descendant(of: at.line, matching: find.byType(RichText)),
          );
          await drag(tester, from, to);
          expect(await copy(tester), letters.substring(5, 11));
          expect(left.selections.every((s) => s.isCollapsed), isTrue, reason: 'the left line holds no selection');
          await tester.pump(const Duration(seconds: 1));
          // A double click selects the word `abc…789`, a triple click the line.
          await click(tester, Offset(glyphOf(tester, right, 10).center.dx, at.middle), 2);
          expect(await copy(tester), letters, reason: 'double click');
          await tester.pump(const Duration(seconds: 1));
          await click(tester, Offset(glyphOf(tester, right, 10).center.dx, at.middle), 3);
          expect(await copy(tester), text, reason: 'triple click');
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'side by side, a drag from a long left line into the right cell stops at the left cell\'s last character shown '
        '(text or empty cell)',
        (tester) async {
          // A context line shows on both sides; a removed line beside an empty right cell.
          for (final kind in const [' ', '-']) {
            await tester.pumpWidget(
              _ZoomedDiff(
                diff: _file(
                  hunks: <Hunk>[
                    _hunk(<HunkLine>[_line('$kind   1    ${kind == ' ' ? '1' : ' '}|$text')]),
                  ],
                ),
                layout: DiffLayoutSetting.sideBySide,
              ),
            );
            final Finder line = find.text(text).first;
            horizontalOf(tester).jumpTo(glyphOf(tester, line, 4).left - glyphOf(tester, line, 0).left);
            await tester.pump();
            final double middle = glyphOf(tester, line, 5).center.dy;
            final double clip = tester.getRect(find.ancestor(of: line, matching: find.byType(ClipRect)).first).right;
            final from = Offset(glyphOf(tester, line, 5).left + 1, middle);
            // Story 14.37: a drag to the left cell's right padding stops at its last character shown.
            await drag(tester, from, Offset(clip + 4, middle));
            final String shown = (await copy(tester)) ?? '';
            expect(shown.length, lessThan(text.length - 5), reason: 'kind "$kind": the line runs on past the clip');
            await tester.pump(const Duration(seconds: 1));
            expect(glyphOf(tester, line, text.length - 1).right, greaterThan(clip + 60), reason: 'kind "$kind"');
            await drag(tester, from, Offset(clip + 60, middle));
            expect(await copy(tester), shown, reason: 'kind "$kind"');
            await tester.pumpWidget(const SizedBox.shrink());
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a drag past the middle in a side-by-side conflict header or a unified line ends at the pointer; a triple click '
        'there copies the header',
        (tester) async {
          for (final (DiffLayoutSetting layout, String kind) in const [
            (DiffLayoutSetting.sideBySide, '#'),
            (DiffLayoutSetting.unified, ' '),
          ]) {
            await tester.pumpWidget(
              _ZoomedDiff(
                diff: _file(
                  hunks: <Hunk>[
                    _hunk(<HunkLine>[_line('$kind   1    1|$text')]),
                  ],
                ),
                layout: layout,
              ),
            );
            final Finder line = find.text(text);
            final double middle = tester.getRect(find.byType(DiffSelectionContent)).center.dx;
            // The first character wholly right of the middle.
            final int past = List<int>.generate(text.length, (i) => i).firstWhere(
              (i) => glyphOf(tester, line, i).left > middle,
            );
            final double y = glyphOf(tester, line, past).center.dy;
            await drag(
              tester,
              Offset(glyphOf(tester, line, 5).left + 1, y),
              Offset(glyphOf(tester, line, past).right - 1, y),
            );
            expect(await copy(tester), text.substring(5, past + 1), reason: '$layout');
            if (layout == DiffLayoutSetting.sideBySide) {
              await tester.pump(const Duration(seconds: 1));
              // The header's one cell starts left of the middle: a drag that starts right of the middle keeps it.
              await drag(
                tester,
                Offset(glyphOf(tester, line, past).right - 1, y),
                Offset(glyphOf(tester, line, 5).left + 1, y),
              );
              expect(await copy(tester), text.substring(5, past + 1), reason: 'a drag from right of the middle');
              await tester.pump(const Duration(seconds: 1));
              // The header's text starts left of the middle: a click right of it keeps the left side.
              await click(tester, glyphOf(tester, line, past).center, 3);
              expect(await copy(tester), text, reason: 'triple click past the middle');
            }
            await tester.pumpWidget(const SizedBox.shrink());
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );
    });

    testWidgets('a selection drag held below the bottom edge scrolls the diff down and the selection follows', (
      tester,
    ) async {
      await tester.pumpWidget(_ZoomedDiff(diff: newFile(400), layout: DiffLayoutSetting.unified, zoom: 1.1));
      final ScrollController vertical = verticalOf(tester);
      final Rect body = tester.getRect(find.byType(ZsScrollArea));
      final Offset from = tester.getRect(find.text('line 2')).centerLeft + const Offset(1, 0);
      final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await tester.pump();
      await mouse.moveTo(from + const Offset(0, 20));
      await tester.pump();
      await mouse.moveTo(Offset(from.dx, body.bottom + 30));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(vertical.offset, greaterThan(200), reason: 'the held drag scrolls the diff');
      final RenderParagraph far = tester.renderObject(
        find.descendant(of: find.text('line 25'), matching: find.byType(RichText)),
      );
      expect(far.selections.any((s) => !s.isCollapsed), isTrue, reason: 'the selection extends while it scrolls');
      await mouse.up();
      await tester.pump();
      final double stopped = vertical.offset;
      expect(stopped, lessThan(vertical.position.maxScrollExtent - 1000), reason: 'released well before the end');
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      // At most the one step already under way (20 points) finishes.
      expect(vertical.offset, closeTo(stopped, 20), reason: 'a released drag stops scrolling');
    });

    testWidgets(
      'a selection drag held past the right edge scrolls sideways; the copy still starts at the press (both layouts)',
      (tester) async {
        String text(int n) => '${'.' * 5}line $n${'.' * 80}';
        final FileDiff long = _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[for (var n = 1; n <= 5; n++) _line('+     ${'$n'.padLeft(4)}|${text(n)}')]),
          ],
        );
        for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
          await tester.pumpWidget(_ZoomedDiff(diff: long, layout: layout, zoom: 1.1));
          final ScrollController horizontal = horizontalOf(tester);
          final Rect body = tester.getRect(find.byType(ZsScrollArea));
          final RenderParagraph paragraph = tester.renderObject(
            find.descendant(of: find.text(text(3)), matching: find.byType(RichText)),
          );
          // The press lands on the "l" of "line 3".
          final TextBox l = paragraph.getBoxesForSelection(const TextSelection(baseOffset: 5, extentOffset: 6)).single;
          final Offset from = paragraph.localToGlobal(Offset(l.left + 1, (l.top + l.bottom) / 2));
          final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
          addTearDown(mouse.removePointer);
          await tester.pump();
          await mouse.moveTo(from + const Offset(20, 0));
          await tester.pump();
          await mouse.moveTo(Offset(body.right + 30, from.dy));
          for (var i = 0; i < 20; i++) {
            await tester.pump(const Duration(milliseconds: 50));
          }
          expect(horizontal.offset, greaterThan(30), reason: '$layout: the held drag scrolls sideways');
          await mouse.up();
          await tester.pump();
          final String copied = (await copy(tester)) ?? '';
          expect(copied, startsWith('line 3...'), reason: '$layout: "$copied"');
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'a sideways scroll during a held drag: a line or cell the drag reaches later is selected from its start (both '
      'layouts)',
      (tester) async {
        String left(int n) => 'old $n${'.' * 90}';
        String right(int n) => 'new $n${'.' * 90}';
        final FileDiff changed = _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[
              for (var n = 1; n <= 5; n++) _line('-${'$n'.padLeft(4)}     |${left(n)}'),
              for (var n = 1; n <= 5; n++) _line('+     ${'$n'.padLeft(4)}|${right(n)}'),
            ]),
          ],
        );
        RenderParagraph paragraph(String text) =>
            tester.renderObject(find.descendant(of: find.text(text), matching: find.byType(RichText)));
        for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
          final sides = layout == DiffLayoutSetting.sideBySide;
          await tester.pumpWidget(_ZoomedDiff(diff: changed, layout: layout, zoom: 1.1));
          final RenderParagraph pressed = paragraph(left(2));
          // Index 15 lands on a dot past "old 2".
          final TextBox glyph = pressed
              .getBoxesForSelection(const TextSelection(baseOffset: 15, extentOffset: 16))
              .single;
          final Offset from = pressed.localToGlobal(Offset(glyph.left + 1, (glyph.top + glyph.bottom) / 2));
          final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
          await tester.pump();
          // The drag starts inside the pressed cell, before the scroll, so it never touches row 2's right cell yet.
          final Offset dragged = from - const Offset(20, 0);
          await mouse.moveTo(dragged);
          await tester.pump();
          final ScrollController horizontal = horizontalOf(tester);
          // Side by side, 30 points of overshoot put row 2's right text clearly under the press point (the
          // precondition below checks it). Unified, the lines below the pressed one move by as much.
          final double d = sides ? paragraph(right(2)).localToGlobal(Offset.zero).dx - from.dx + 30 : 60;
          expect(d, lessThan(horizontal.position.maxScrollExtent), reason: '$layout');
          horizontal.jumpTo(d);
          await tester.pump();
          // Without this the unshifted replay of the start edge would land left of the right text and still pass.
          if (sides) {
            expect(
              paragraph(right(2)).localToGlobal(Offset.zero).dx,
              lessThan(from.dx),
              reason: "row 2's right text starts left of the press point",
            );
          }
          final RenderParagraph target = paragraph(left(4));
          final to = Offset(from.dx, target.localToGlobal(Offset(0, target.size.height / 2)).dy);
          for (var i = 1; i <= 10; i++) {
            await mouse.moveTo(Offset.lerp(dragged, to, i / 10)!);
            await tester.pump();
          }
          await mouse.up();
          await mouse.removePointer();
          await tester.pump();
          final String copied = (await copy(tester)) ?? '';
          // The selection starts where the press was, and row 3 is whole. Side by side, the drag started on the left:
          // the copy holds the left side's lines only.
          expect(copied, startsWith('${left(2).substring(15)}\n${left(3)}\nold 4'), reason: '$layout: "$copied"');
          expect(copied, isNot(contains('new')), reason: '$layout: "$copied"');
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'side by side, a drag starting in a right cell over several rows copies only the right lines, one per line',
      (tester) async {
        String left(int n) => 'old $n${'.' * 30}';
        String right(int n) => 'new $n${'.' * 30}';
        final FileDiff changed = _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[
              for (var n = 1; n <= 5; n++) _line('-${'$n'.padLeft(4)}     |${left(n)}'),
              for (var n = 1; n <= 5; n++) _line('+     ${'$n'.padLeft(4)}|${right(n)}'),
            ]),
          ],
        );
        RenderParagraph paragraph(String text) =>
            tester.renderObject(find.descendant(of: find.text(text), matching: find.byType(RichText)));
        await tester.pumpWidget(_ZoomedDiff(diff: changed, layout: DiffLayoutSetting.sideBySide, zoom: 1.1));
        final RenderParagraph pressed = paragraph(right(2));
        // Index 15 lands on a dot past "new 2".
        final TextBox glyph = pressed
            .getBoxesForSelection(const TextSelection(baseOffset: 15, extentOffset: 16))
            .single;
        final Offset from = pressed.localToGlobal(Offset(glyph.left + 1, (glyph.top + glyph.bottom) / 2));
        final RenderParagraph target = paragraph(right(4));
        final Offset to = target.localToGlobal(Offset(target.size.width - 1, target.size.height / 2));
        await drag(tester, from, to);
        final String copied = (await copy(tester)) ?? '';
        expect(copied, '${right(2).substring(15)}\n${right(3)}\n${right(4)}');
        // Only the right side shows the selection: a left cell the drag crossed is selected, its highlight hidden.
        bool shows(RenderParagraph shown) => shown.selections.isNotEmpty && (shown.selectionColor?.a ?? 0) > 0;
        for (var n = 2; n <= 4; n++) {
          expect(shows(paragraph(right(n))), isTrue, reason: right(n));
        }
        expect(paragraph(left(3)).selections, isNotEmpty, reason: left(3));
        expect(shows(paragraph(left(3))), isFalse, reason: left(3));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets('side by side: a long line scrolls both sides\' text by the same distance; the numbers stay', (
      tester,
    ) async {
      final left = 'old ${'a' * 90}';
      final right = 'new ${'b' * 90}';
      final FileDiff long = _file(
        hunks: <Hunk>[
          _hunk(<HunkLine>[
            _line('-   7     |$left'),
            _line('+        9|$right'),
          ]),
        ],
      );
      await tester.pumpWidget(_ZoomedDiff(diff: long, layout: DiffLayoutSetting.sideBySide));
      final ScrollController horizontal = horizontalOf(tester);
      final double extent = horizontal.position.maxScrollExtent;
      expect(extent, greaterThan(0));
      Offset at(String text) => tester.getTopLeft(find.text(text));
      final Offset leftBefore = at(left);
      final Offset rightBefore = at(right);
      final Offset sevenBefore = at('7');
      final Offset nineBefore = at('9');
      horizontal.jumpTo(40);
      await tester.pump();
      expect(at(left), leftBefore - const Offset(40, 0));
      expect(at(right), rightBefore - const Offset(40, 0));
      expect(at('7'), sevenBefore, reason: 'the left number stays');
      expect(at('9'), nineBefore, reason: 'the right number stays');
      // At the end the wider text's end meets its cell's edge: the extent is the widest cell text's overflow.
      horizontal.jumpTo(extent);
      await tester.pump();
      final Finder rightText = find.text(right);
      final double clipRight = tester
          .getRect(find.ancestor(of: rightText, matching: find.byType(ClipRect)).first)
          .right;
      expect(tester.getRect(rightText).right, closeTo(clipRight, 1));

      await tester.pumpWidget(_ZoomedDiff(diff: newFile(2), layout: DiffLayoutSetting.sideBySide));
      expect(horizontalOf(tester).position.maxScrollExtent, 0, reason: 'short lines: nothing to scroll');
    });

    testWidgets('side by side with the sides together, the lines lie under no horizontal scroll view, and at the end a '
        'conflict header wider than every cell meets its slot\'s right edge', (tester) async {
      final header = '<<<<<<< conflict ${'h' * 120}';
      final FileDiff conflict = _file(
        hunks: <Hunk>[
          _hunk(<HunkLine>[
            _line('#         |$header'),
            _line('-   7     |old a'),
            _line('+        9|new b'),
          ]),
        ],
      );
      await tester.pumpWidget(_ZoomedDiff(diff: conflict, layout: DiffLayoutSetting.sideBySide));
      final Finder text = find.text(header);
      final ScrollController horizontal = horizontalOf(tester);
      horizontal.jumpTo(horizontal.position.maxScrollExtent);
      await tester.pump();
      final double clipRight = tester.getRect(find.ancestor(of: text, matching: find.byType(ClipRect)).first).right;
      expect(tester.getRect(text).right, closeTo(clipRight, 1), reason: 'the header\'s whole overflow');
      for (final line in <String>[header, 'old a', 'new b']) {
        expect(
          find.ancestor(
            of: find.text(line),
            matching: find.byWidgetPredicate(
              (widget) => widget is SingleChildScrollView && widget.scrollDirection == Axis.horizontal,
            ),
          ),
          findsNothing,
          reason: '$line: no horizontal scroll view around it',
        );
      }
    });

    testWidgets('side by side with the sides together, a mode note wider than the body adds nothing to the sideways '
        'extent', (tester) async {
      final FileDiff mode = _file(
        modeChange: true,
        hunks: <Hunk>[
          _hunk(<HunkLine>[_line('-   1     |a'), _line('+        1|b')]),
        ],
      );
      await tester.pumpWidget(_ZoomedDiff(diff: mode, layout: DiffLayoutSetting.sideBySide, width: 200));
      final Finder note = find.byKey(const ValueKey<String>('inspector-diff-note'));
      expect(
        tester.renderObject<RenderBox>(note).getMaxIntrinsicWidth(double.infinity),
        greaterThan(200),
        reason: 'the note on one line is wider than the body',
      );
      expect(horizontalOf(tester).position.maxScrollExtent, 0, reason: 'short lines: nothing to scroll');
    });

    testWidgets('unified: a long line\'s text moves by the scroll, the numbers stay; at the end the widest line\'s end '
        'meets its clip, 10 px before the row\'s end', (tester) async {
      final short = 'old ${'a' * 60}';
      final long = 'new ${'b' * 90}';
      final FileDiff lines = _file(
        hunks: <Hunk>[
          _hunk(<HunkLine>[
            _line('-   7     |$short'),
            _line('+        9|$long'),
          ]),
        ],
      );
      await tester.pumpWidget(_ZoomedDiff(diff: lines, layout: DiffLayoutSetting.unified));
      final ScrollController horizontal = horizontalOf(tester);
      final double extent = horizontal.position.maxScrollExtent;
      expect(extent, greaterThan(40));
      Offset at(String text) => tester.getTopLeft(find.text(text));
      final Offset longBefore = at(long);
      final Offset sevenBefore = at('7');
      final Offset nineBefore = at('9');
      horizontal.jumpTo(40);
      await tester.pump();
      expect(at(long), longBefore - const Offset(40, 0));
      expect(at('7'), sevenBefore, reason: 'the old number stays');
      expect(at('9'), nineBefore, reason: 'the new number stays');
      horizontal.jumpTo(extent);
      await tester.pump();
      final double rowRight = tester.getRect(_rowOf(long, DiffLayoutSetting.unified)).right;
      expect(tester.getRect(find.text(long)).right, closeTo(rowRight - 10, 1), reason: 'the widest line ends there');
      final Rect clip = tester.getRect(find.ancestor(of: find.text(long), matching: find.byType(ClipRect)).first);
      expect(clip.right, closeTo(rowRight - 10, 1), reason: 'its clip');
      final double numbersRight = tester
          .getRect(
            find.descendant(
              of: _rowOf(long, DiffLayoutSetting.unified),
              matching: find.byKey(const ValueKey<String>('inspector-line-pin')),
            ),
          )
          .right;
      expect(clip.left, closeTo(numbersRight, .01), reason: 'the clip starts where the numbers end');
    });

    testWidgets('a switch between unified and side by side, the sides together or apart, keeps the sideways offset', (
      tester,
    ) async {
      final FileDiff long = _file(
        hunks: <Hunk>[
          _hunk(<HunkLine>[
            _line('-   7     |old ${'a' * 90}'),
            _line('+        9|new ${'b' * 90}'),
          ]),
        ],
      );
      for (final together in const [true, false]) {
        Widget shown(DiffLayoutSetting layout) => _ZoomedDiff(diff: long, layout: layout, scrollTogether: together);
        await tester.pumpWidget(shown(DiffLayoutSetting.unified));
        horizontalOf(tester).jumpTo(40);
        await tester.pump();
        await tester.pumpWidget(shown(DiffLayoutSetting.sideBySide));
        await tester.pump();
        final ZsScrollArea area = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea));
        expect(
          <double?>[area.horizontalController!.offset, area.trailingHorizontalController?.offset],
          <double?>[40, if (together) null else 40],
          reason: 'unified to side by side, together: $together',
        );
        await tester.pumpWidget(shown(DiffLayoutSetting.unified));
        await tester.pump();
        expect(horizontalOf(tester).offset, 40, reason: 'side by side to unified, together: $together');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets(
      'unified, a drag that starts on the mode row right of the middle and ends on a line copies the lines selected',
      (tester) async {
        final FileDiff mode = _file(
          modeChange: true,
          hunks: <Hunk>[
            _hunk(<HunkLine>[for (var n = 1; n <= 4; n++) _line('+        $n|line $n')]),
          ],
        );
        await tester.pumpWidget(_ZoomedDiff(diff: mode, layout: DiffLayoutSetting.unified));
        final Rect note = tester.getRect(find.byKey(const ValueKey<String>('inspector-diff-note')));
        final Rect body = tester.getRect(find.byType(DiffSelectionContent));
        final from = Offset(body.center.dx + 40, note.center.dy);
        expect(note.contains(from), isTrue, reason: 'the start is on the mode row');
        await drag(tester, from, tester.getRect(find.text('line 3')).centerRight + const Offset(20, 0));
        expect(numbers((await copy(tester)) ?? ''), <int>[1, 2, 3]);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'in a narrow body, a whitespace gap row\'s Show lies inside the body and opens the gap, in every layout, the '
      'sides together and apart',
      (tester) async {
        for (final (DiffLayoutSetting layout, bool together) in const <(DiffLayoutSetting, bool)>[
          (DiffLayoutSetting.unified, true),
          (DiffLayoutSetting.sideBySide, true),
          (DiffLayoutSetting.sideBySide, false),
        ]) {
          final what = '$layout, together: $together';
          // 300 wide, the whitespace gap row's text and its Show are wider than the body.
          await tester.pumpWidget(
            _ZoomedDiff(
              diff: _textFieldFile(),
              ignoring: _textFieldIgnoring(),
              layout: layout,
              scrollTogether: together,
              width: 300,
            ),
          );
          final Finder show = find.bySemanticsIdentifier('inspector-gap-show');
          final Rect body = tester.getRect(find.byType(ZsScrollArea));
          expect(body.expandToInclude(tester.getRect(show)), body, reason: '$what: Show lies inside the body');
          final Finder text = find.byKey(const ValueKey<String>('inspector-gap-text'));
          final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(text);
          expect(
            paragraph.size.width,
            lessThan(paragraph.getMaxIntrinsicWidth(double.infinity)),
            reason: '$what: the text is cut',
          );
          expect(tester.widget<Text>(text).overflow, TextOverflow.ellipsis, reason: '$what: with an ellipsis');
          await tester.tap(show);
          await tester.pump();
          // The new side's line: unified's only line, side by side the right cell.
          expect(find.text('        focusNode: focusNode,'), findsOneWidget, reason: '$what: the gap opened');
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
    );

    testWidgets('ensureVisible and showOnScreen scroll a text into its slot', (
      tester,
    ) async {
      final String long = 'x' * 150;
      final FileDiff diff = _file(
        hunks: <Hunk>[
          _hunk(<HunkLine>[
            _line('-   1     |old $long'),
            _line('+        1|new $long'),
            _line('    2    2|short'),
          ]),
        ],
      );
      final reveals = <(String, Future<void> Function(Finder))>[
        ('ensureVisible', tester.ensureVisible),
        ('showOnScreen', (text) async => tester.renderObject(text).showOnScreen()),
      ];
      for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
        await tester.pumpWidget(_ZoomedDiff(diff: diff, layout: layout, scrollTogether: false));
        final ZsScrollArea area = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea));
        final ScrollController left = area.horizontalController!;
        final ScrollController? right = area.trailingHorizontalController;
        // Unified one 'short'; apart the left side's, then the right side's, each on its side's scroll.
        for (final (Finder short, ScrollController side, ScrollController? other)
            in <(Finder, ScrollController, ScrollController?)>[
              (find.text('short').first, left, right),
              if (right != null) (find.text('short').last, right, left),
            ]) {
          Rect clip() => tester.getRect(find.ancestor(of: short, matching: find.byType(ClipRect)).first);
          bool inside() => clip().expandToInclude(tester.getRect(short)) == clip();
          for (final (String how, Future<void> Function(Finder) reveal) in reveals) {
            final what = '$layout, ${side == left ? 'left' : 'right'}, $how';
            left.jumpTo(left.position.maxScrollExtent);
            right?.jumpTo(right.position.maxScrollExtent);
            await tester.pump();
            final double? otherEnd = other?.offset;
            expect(inside(), isFalse, reason: '$what: scrolled past the text');
            await reveal(short);
            await tester.pump();
            expect(inside(), isTrue, reason: '$what: the text lies inside its slot');
            expect(side.offset, 0, reason: '$what: its side scrolls just to the text');
            expect(other?.offset, otherEnd, reason: '$what: the other side stays');
          }
        }
        // A text wider than its slot shows from its left edge.
        final ScrollController wideSide = right ?? left;
        for (final (String how, Future<void> Function(Finder) reveal) in reveals) {
          wideSide.jumpTo(0);
          await tester.pump();
          await reveal(find.text('new $long'));
          await tester.pump();
          expect(wideSide.offset, 0, reason: '$layout, $how: a wide text from its left edge');
        }
      }
      // Sides together the one scroll moves both sides' texts, and the slot reveals its text as apart.
      await tester.pumpWidget(_ZoomedDiff(diff: diff, layout: DiffLayoutSetting.sideBySide));
      final ScrollController together = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea)).horizontalController!;
      final Finder short = find.text('short').last;
      Rect clip() => tester.getRect(find.ancestor(of: short, matching: find.byType(ClipRect)).first);
      for (final (String how, Future<void> Function(Finder) reveal) in reveals) {
        together.jumpTo(together.position.maxScrollExtent);
        await tester.pump();
        await reveal(short);
        await tester.pump();
        expect(together.offset, 0, reason: 'together, $how: just to the text');
        expect(clip().expandToInclude(tester.getRect(short)), clip(), reason: 'together, $how: inside its slot');
      }
    });

    testWidgets(
      'a text scrolled out of view sideways stays in the semantics tree, hidden, in every layout; its '
      'showOnScreen scrolls it into view',
      (tester) async {
        // VoiceOver reaches a node only while it is in the semantics tree, and moves to it by its showOnScreen.
        Future<void> reach(String what, Finder target, SemanticsNodePredicate isTarget) async {
          Rect clip() => tester.getRect(find.ancestor(of: target, matching: find.byType(ClipRect)).first);
          final SemanticsFinder hidden = find.semantics.byPredicate(
            (node) => isTarget(node) && node.flagsCollection.isHidden,
          );
          expect(clip().overlaps(tester.getRect(target)), isFalse, reason: '$what: scrolled fully out of its slot');
          expect(hidden, findsOne, reason: '$what: in the semantics tree, hidden');
          final SemanticsNode node = hidden.evaluate().single;
          node.owner!.performAction(node.id, SemanticsAction.showOnScreen);
          await tester.pump();
          expect(clip().expandToInclude(tester.getRect(target)), clip(), reason: '$what: it lies inside its slot');
          expect(hidden, findsNothing, reason: '$what: shown');
        }

        final FileDiff diff = _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[
              _line('-   1     |old ${'x' * 150}'),
              _line('+        1|new ${'x' * 150}'),
              _line('    2    2|short'),
            ]),
          ],
        );
        for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
          await tester.pumpWidget(_ZoomedDiff(diff: diff, layout: layout, scrollTogether: false, width: 300));
          final ZsScrollArea area = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea));
          final ScrollController left = area.horizontalController!;
          final ScrollController? right = area.trailingHorizontalController;
          // Apart one side at a time, so that only its 'short' is out of view.
          for (final (Finder short, ScrollController side, ScrollController? other)
              in <(Finder, ScrollController, ScrollController?)>[
                (find.text('short').first, left, right),
                if (right != null) (find.text('short').last, right, left),
              ]) {
            side.jumpTo(side.position.maxScrollExtent);
            other?.jumpTo(0);
            await tester.pump();
            await reach(
              '$layout, ${side == left ? 'left' : 'right'}, a line\'s text',
              short,
              (node) => node.label == 'short',
            );
            expect(other?.offset, other == null ? null : 0, reason: '$layout: the other side stays');
          }
        }

        // Sides together a cell's text scrolled out of its cell stays in the tree as well.
        await tester.pumpWidget(_ZoomedDiff(diff: diff, layout: DiffLayoutSetting.sideBySide, width: 300));
        final ScrollController together = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea)).horizontalController!;
        together.jumpTo(together.position.maxScrollExtent);
        await tester.pump();
        final Finder short = find.text('short').last;
        expect(
          tester
              .getRect(find.ancestor(of: short, matching: find.byType(ClipRect)).first)
              .overlaps(tester.getRect(short)),
          isFalse,
          reason: 'together: scrolled fully out of its cell',
        );
        expect(
          find.semantics.byPredicate((node) => node.label == 'short' && node.flagsCollection.isHidden),
          findsNWidgets(2),
          reason: 'together: both cells\' texts in the semantics tree, hidden',
        );
        // Both nodes carry the same label, so one is taken by its id; the one scroll moves both cells' texts.
        final int one = find.semantics
            .byPredicate((node) => node.label == 'short' && node.flagsCollection.isHidden)
            .evaluate()
            .last
            .id;
        await reach('together, a line\'s text', short, (node) => node.id == one && node.label == 'short');
        expect(together.offset, 0, reason: 'together: just to the text');
      },
    );

    testWidgets('a horizontal wheel and Shift + wheel below the last line scroll sideways (both layouts)', (
      tester,
    ) async {
      final FileDiff short = _file(
        hunks: <Hunk>[
          _hunk(<HunkLine>[
            _line('+        1|let message = "${'x' * 120}";'),
            _line('+        2|short'),
          ]),
        ],
      );
      for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
        await tester.pumpWidget(_ZoomedDiff(diff: short, layout: layout));
        final ScrollController horizontal = horizontalOf(tester);
        expect(horizontal.position.maxScrollExtent, greaterThan(100), reason: '$layout');
        final Rect body = tester.getRect(find.byType(ZsScrollArea));
        final below = Offset(body.center.dx, body.bottom - 40);
        expect(below.dy, greaterThan(tester.getRect(find.text('short')).bottom + 20), reason: 'below the last line');
        final pointer = TestPointer(1, PointerDeviceKind.mouse);
        await tester.sendEventToBinding(pointer.hover(below));
        await tester.sendEventToBinding(pointer.scroll(const Offset(50, 0)));
        await tester.pump();
        expect(horizontal.offset, 50, reason: '$layout: a horizontal wheel delta');
        horizontal.jumpTo(0);
        await tester.pump();
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendEventToBinding(pointer.scroll(const Offset(0, 50)));
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pump();
        expect(horizontal.offset, 50, reason: '$layout: Shift + wheel');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('a trackpad swipe sideways below the last line scrolls sideways (both layouts)', (tester) async {
      final FileDiff short = _file(
        hunks: <Hunk>[
          _hunk(<HunkLine>[
            _line('+        1|let message = "${'x' * 120}";'),
            _line('+        2|short'),
          ]),
        ],
      );
      for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
        await tester.pumpWidget(_ZoomedDiff(diff: short, layout: layout));
        final ScrollController horizontal = horizontalOf(tester);
        final Rect body = tester.getRect(find.byType(ZsScrollArea));
        final below = Offset(body.center.dx, body.bottom - 40);
        final pointer = TestPointer(2, PointerDeviceKind.trackpad);
        await tester.sendEventToBinding(pointer.panZoomStart(below));
        for (var i = 1; i <= 8; i++) {
          await tester.sendEventToBinding(pointer.panZoomUpdate(below, pan: Offset(-10.0 * i, 0)));
          await tester.pump();
        }
        await tester.sendEventToBinding(pointer.panZoomEnd());
        await tester.pump();
        expect(horizontal.offset, greaterThan(0), reason: '$layout');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('the mode row stays in view while the lines scroll sideways (both layouts)', (tester) async {
      final FileDiff mode = _file(
        modeChange: true,
        hunks: <Hunk>[
          _hunk(<HunkLine>[_line('+        1|let message = "${'x' * 120}";')]),
        ],
      );
      final Finder note = find.byKey(const ValueKey<String>('inspector-diff-note'));
      for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
        await tester.pumpWidget(_ZoomedDiff(diff: mode, layout: layout));
        expect(note, findsOneWidget, reason: '$layout');
        final double before = tester.getTopLeft(note).dx;
        final ScrollController horizontal = horizontalOf(tester);
        expect(horizontal.position.maxScrollExtent, greaterThan(0), reason: '$layout');
        horizontal.jumpTo(horizontal.position.maxScrollExtent);
        await tester.pump();
        expect(tester.getTopLeft(note).dx, before, reason: '$layout');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('unbounded (the operation view) both layouts scroll sideways', (tester) async {
      final FileDiff long = _file(
        hunks: <Hunk>[
          _hunk(<HunkLine>[_line('+        1|let message = "${'x' * 120}";')]),
        ],
      );
      for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
        await tester.pumpWidget(_ZoomedDiff(diff: long, layout: layout, bounded: false));
        expect(tester.takeException(), isNull);
        final ScrollController horizontal = horizontalOf(tester);
        expect(horizontal.position.maxScrollExtent, greaterThan(100), reason: '$layout');
        final pointer = TestPointer(1, PointerDeviceKind.mouse);
        // Above the horizontal bar's gutter, which covers the bottom of a one-line body.
        await tester.sendEventToBinding(
          pointer.hover(tester.getRect(find.byType(ZsScrollArea)).topCenter + const Offset(0, 4)),
        );
        await tester.sendEventToBinding(pointer.scroll(const Offset(50, 0)));
        await tester.pump();
        expect(horizontal.offset, 50, reason: '$layout');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets(
      'a drag over an empty line copies it as an empty line (both layouts)',
      (tester) async {
        final FileDiff blank = _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[
              _line('+     ${'1'.padLeft(4)}|first'),
              _line('+     ${'2'.padLeft(4)}|'),
              _line('+     ${'3'.padLeft(4)}|third'),
            ]),
          ],
        );
        for (final DiffLayoutSetting layout in DiffLayoutSetting.values) {
          await tester.pumpWidget(_ZoomedDiff(diff: blank, layout: layout));
          final Rect first = tester.getRect(find.text('first'));
          final Rect third = tester.getRect(find.text('third'));
          await drag(tester, first.centerLeft + const Offset(1, 0), third.centerRight + const Offset(20, 0));
          expect(await copy(tester), 'first\n\nthird', reason: '$layout');
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    /// The clipboard after a drag from the start of the line [first] to 20 px past the end of the line [last]'s text in
    /// the unified [diff] (shown at `-w` as [ignoring] lists it, when given), or the other way round when [upward].
    Future<String?> copyLines(
      WidgetTester tester,
      FileDiff diff, {
      bool wordMarks = true,
      bool upward = false,
      String first = 'line two',
      String last = 'line four',
      FileDiff? ignoring,
    }) async {
      await tester.pumpWidget(
        _ZoomedDiff(diff: diff, layout: DiffLayoutSetting.unified, wordMarks: wordMarks, ignoring: ignoring),
      );
      final Offset top = tester.getRect(find.text(first)).centerLeft + const Offset(1, 0);
      // The line's text box spans the row, so its end is its last glyph's right edge, inside the view.
      final RenderParagraph end = tester.renderObject(
        find.descendant(of: find.text(last), matching: find.byType(RichText)),
      );
      final TextBox glyph = end.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: last.length)).last;
      final Offset bottom = end.localToGlobal(Offset(glyph.right + 20, (glyph.top + glyph.bottom) / 2));
      expect(tester.getRect(find.byType(InspectorDiffView)).contains(bottom), isTrue, reason: 'inside the view');
      await drag(tester, upward ? bottom : top, upward ? top : bottom);
      final String? copied = await copy(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      return copied;
    }

    // jj's default draws the change as one shared row; Inline changes "Never" as a removed and an added row.
    final FileDiff shared = _file(
      hunks: <Hunk>[
        _hunk(<HunkLine>[
          _line('    2    2|line two'),
          _line('~   3    3|line [-three-]{+THREE+}'),
          _line('    4    4|line four'),
        ]),
      ],
    );
    final FileDiff twoRows = _file(
      hunks: <Hunk>[
        _hunk(<HunkLine>[
          _line('    2    2|line two'),
          _line('-   3     |line [-three-]'),
          _line('+        3|line {+THREE+}'),
          _line('    4    4|line four'),
        ]),
      ],
    );

    testWidgets(
      'unified, a drag over a shared row copies its old line, then its new line, each on its own line',
      (tester) async {
        expect(await copyLines(tester, shared), 'line two\nline three\nline THREE\nline four');
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'unified, a shared row copies as the removed and the added row of Inline changes "Never" do',
      (tester) async {
        final String? never = await copyLines(tester, twoRows);
        expect(never, 'line two\nline three\nline THREE\nline four');
        expect(await copyLines(tester, shared), never);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'unified, a shared row copies as its old and new line upward and with Changed words off too',
      (tester) async {
        const expected = 'line two\nline three\nline THREE\nline four';
        expect(await copyLines(tester, twoRows, upward: true), expected, reason: 'upward, two rows');
        expect(await copyLines(tester, shared, upward: true), expected, reason: 'upward');
        expect(await copyLines(tester, shared, wordMarks: false), expected, reason: 'Changed words off');
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'unified, a shared row that changes only its line ending copies as two lines, as "Never" shows it',
      (tester) async {
        final FileDiff ending = _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[
              _line('    2    2|line two'),
              _line('~   3    3|line three[-\r-]'),
              _line('    4    4|line four'),
            ]),
          ],
        );
        expect(await copyLines(tester, ending), 'line two\nline three\nline three\nline four');
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'unified, a line jj splits over several shared rows copies as "Never" does: the old line, then the new lines',
      (tester) async {
        const old2454 = '        .map_err(|err| GitResetHeadError::from_git(err.into_error()))?;';
        // Inline changes "Never" shows the block as its old line, then its six new lines.
        final FileDiff never = _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[
              _line(_jj.first),
              _line('-2454     |$old2454'),
              _line('+     2454|        .map_err(|err| {'),
              for (final String s in _jj.sublist(2, 6)) _line(s),
              _line('+     2459|        .map_err(GitResetHeadError::from_git)?;'),
              _line(_jj.last),
            ]),
          ],
        );
        final FileDiff split = _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[for (final String s in _jj) _line(s)]),
          ],
        );
        Future<String?> copyBlock(FileDiff diff) =>
            copyLines(tester, diff, first: '        .into_inner()', last: '    lock.commit()');
        final String? shown = await copyBlock(never);
        expect(
          shown,
          <String>[
            '        .into_inner()',
            old2454,
            '        .map_err(|err| {',
            '            let (source, out) = err.into_parts();',
            '            let path = out.get_ref().lock_path().to_owned();',
            '            PathError { path, source }',
            '        })',
            '        .map_err(GitResetHeadError::from_git)?;',
            '    lock.commit()',
          ].join('\n'),
        );
        expect(await copyBlock(split), shown);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'unified, a selection that holds only some rows of a split line copies each row as its old, then its new part',
      (tester) async {
        final FileDiff split = _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[for (final String s in _jj) _line(s)]),
          ],
        );
        const added = <String>[
          '            let (source, out) = err.into_parts();',
          '            let path = out.get_ref().lock_path().to_owned();',
          '            PathError { path, source }',
          '        })',
        ];
        // From the first added row: row 2454/2459 keeps its old part beside its new line.
        expect(
          await copyLines(tester, split, first: added.first, last: '    lock.commit()'),
          <String>[
            ...added,
            'GitResetHeadError::from_git(err.into_error()))?;',
            '        .map_err(GitResetHeadError::from_git)?;',
            '    lock.commit()',
          ].join('\n'),
        );
        // To the end of the last added row: row 2454/2454 copies its old part, then its new line.
        expect(
          await copyLines(tester, split, first: '        .into_inner()', last: added.last),
          <String>['        .into_inner()', '        .map_err(|err| ', '        .map_err(|err| {', ...added].join('\n'),
        );
        // From inside row 2454/2454, at its ".": that part as shown, then the other rows one by one.
        await tester.pumpWidget(_ZoomedDiff(diff: split, layout: DiffLayoutSetting.unified));
        final RenderParagraph first = tester.renderObject(
          find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText() == '        .map_err(|err| {'),
        );
        final RenderParagraph last = tester.renderObject(
          find.descendant(of: find.text('    lock.commit()'), matching: find.byType(RichText)),
        );
        final TextBox dot = first.getBoxesForSelection(const TextSelection(baseOffset: 8, extentOffset: 9)).single;
        final TextBox end = last.getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 17)).last;
        await drag(
          tester,
          first.localToGlobal(Offset(dot.left + 1, (dot.top + dot.bottom) / 2)),
          last.localToGlobal(Offset(end.right + 20, (end.top + end.bottom) / 2)),
        );
        expect(
          await copy(tester),
          <String>[
            '.map_err(|err| {',
            ...added,
            'GitResetHeadError::from_git(err.into_error()))?;',
            '        .map_err(GitResetHeadError::from_git)?;',
            '    lock.commit()',
          ].join('\n'),
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'unified, removed and added rows of one block copy as "Never" shows them: the old lines, then the new lines',
      (tester) async {
        final FileDiff interleaved = _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[
              _line('    2    2|line two'),
              _line('-   3     |line three'),
              _line('+        3|line THREE'),
              _line('-   4     |line 3b'),
              _line('+        4|line 3B'),
              _line('    5    5|line four'),
            ]),
          ],
        );
        expect(await copyLines(tester, interleaved), 'line two\nline three\nline 3b\nline THREE\nline 3B\nline four');
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'unified, a context row or a conflict header between two blocks of one hunk ends the first block',
      (tester) async {
        const first = <String>['-   3     |line a', '+        3|line A', '-   4     |line a2', '+        4|line A2'];
        FileDiff withRow(String between) => _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[
              _line('    2    2|line two'),
              for (final String spec in first) _line(spec),
              _line(between),
              _line('-   6     |line b'),
              _line('+        6|line B'),
              _line('    7    7|line four'),
            ]),
          ],
        );
        expect(
          await copyLines(tester, withRow('    5    5|line five')),
          'line two\nline a\nline a2\nline A\nline A2\nline five\nline b\nline B\nline four',
        );
        expect(
          await copyLines(tester, withRow('#         |%%%%%%%')),
          'line two\nline a\nline a2\nline A\nline A2\n%%%%%%%\nline b\nline B\nline four',
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'unified at -w, change rows on both sides of a closed whitespace gap copy each block as its own old, then new lines',
      (tester) async {
        // Line 2 changed only in whitespace: the read at -w (no context) does not list it, so it hides in a gap row.
        FileDiff read(List<String> specs, {List<String> spaces = const <String>[]}) => FileDiff(
          path: 'src/main.rs',
          kind: FileChangeKind.modified,
          fromPath: null,
          binary: false,
          modeChange: false,
          sections: const <HunkKey>[],
          hunks: <Hunk>[
            _hunk(<HunkLine>[for (final String spec in specs) _line(spec)]),
          ],
          removed: 0,
          added: 0,
          fingerprint: spaces.isEmpty ? 'f' : 'w',
          whitespaceLines: <HunkLine>[for (final String spec in spaces) _line(spec)],
        );
        const changes = <String>['-   1     |line a', '+        1|line A', '-   3     |line b', '+        3|line B'];
        final FileDiff exact = read(<String>[...changes.take(2), '~   2    2|line x{+ +}', ...changes.skip(2)]);
        final FileDiff ignoring = read(changes, spaces: <String>['~   2    2|line x{+ +}']);
        expect(
          await copyLines(tester, exact, ignoring: ignoring, first: 'line a', last: 'line B'),
          'line a\nline A\nline b\nline B',
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'unified, shared rows of two hunks with no line between them copy each as its old line, then its new line',
      (tester) async {
        final FileDiff twoHunks = _file(
          hunks: <Hunk>[
            _hunk(
              <HunkLine>[
                _line('    2    2|line two'),
                _line('~   3    3|line [-three-]{+THREE+}'),
              ],
              before: (start: 2, end: 4),
            ),
            _hunk(
              <HunkLine>[
                _line('~   9    9|line [-nine-]{+NINE+}'),
                _line('   10   10|line four'),
              ],
              before: (start: 9, end: 11),
            ),
          ],
        );
        expect(
          await copyLines(tester, twoHunks),
          'line two\nline three\nline THREE\nline nine\nline NINE\nline four',
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'side by side, a conflict header copied with a selection started on the left shows that selection',
      (tester) async {
        const header = '<<<<<<< conflict 1 of 1';
        final FileDiff conflicted = _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[
              _line('#         |$header'),
              _line('-   1     |old 1'),
              _line('+        1|new 1'),
            ]),
          ],
        );
        await tester.pumpWidget(_ZoomedDiff(diff: conflicted, layout: DiffLayoutSetting.sideBySide));
        final Rect first = tester.getRect(find.text(header));
        final Rect last = tester.getRect(find.text('old 1'));
        await drag(tester, first.centerLeft + const Offset(1, 0), last.centerRight + const Offset(5, 0));
        expect(await copy(tester), '$header\nold 1');
        final RenderParagraph shown = tester.renderObject(
          find.descendant(of: find.text(header), matching: find.byType(RichText)),
        );
        expect(shown.selections, isNotEmpty);
        expect(shown.selectionColor?.a, greaterThan(0));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'unified, a drag ending inside a shared row copies the part it shows',
      (tester) async {
        await tester.pumpWidget(_ZoomedDiff(diff: shared, layout: DiffLayoutSetting.unified));
        final RenderParagraph row = tester.renderObject(
          find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText() == 'line threeTHREE'),
        );
        // The end edge comes down inside "three", before its "r".
        final TextBox glyph = row.getBoxesForSelection(const TextSelection(baseOffset: 7, extentOffset: 8)).single;
        final Rect first = tester.getRect(find.text('line two'));
        await drag(
          tester,
          first.centerLeft + const Offset(1, 0),
          row.localToGlobal(Offset(glyph.left + 1, (glyph.top + glyph.bottom) / 2)),
        );
        expect(await copy(tester), 'line two\nline th');
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'side by side, a drag starting on the left shows the selection on the left side only',
      (tester) async {
        final FileDiff changed = _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[
              for (var n = 1; n <= 3; n++) _line('-${'$n'.padLeft(4)}     |old $n'),
              for (var n = 1; n <= 3; n++) _line('+     ${'$n'.padLeft(4)}|new $n'),
            ]),
          ],
        );
        RenderParagraph paragraph(String text) =>
            tester.renderObject(find.descendant(of: find.text(text), matching: find.byType(RichText)));
        // A selection shows where the paragraph holds one and paints it in a visible colour.
        bool shows(String text) {
          final RenderParagraph shown = paragraph(text);
          return shown.selections.isNotEmpty && (shown.selectionColor?.a ?? 0) > 0;
        }

        await tester.pumpWidget(_ZoomedDiff(diff: changed, layout: DiffLayoutSetting.sideBySide));
        final Rect first = tester.getRect(find.text('old 1'));
        final Rect last = tester.getRect(find.text('old 3'));
        await drag(tester, first.centerLeft + const Offset(1, 0), last.centerRight + const Offset(5, 0));
        expect(await copy(tester), 'old 1\nold 2\nold 3');
        for (var n = 1; n <= 3; n++) {
          expect(shows('old $n'), isTrue, reason: 'old $n');
          expect(shows('new $n'), isFalse, reason: 'new $n');
        }
        expect(paragraph('new 1').selections, isNotEmpty, reason: 'selected, with its highlight hidden');
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    group('Scroll sides together off', () {
      ScrollController rightOf(WidgetTester tester) =>
          tester.widget<ZsScrollArea>(find.byType(ZsScrollArea)).trailingHorizontalController!;
      final left = 'old ${'a' * 90}';
      final right = 'new ${'b' * 90}';
      // Short rows below the long one keep it above the bottom bar's gutter in an unbounded body.
      final FileDiff long = _file(
        hunks: <Hunk>[
          _hunk(<HunkLine>[
            _line('-   7     |$left'),
            for (var n = 6; n >= 4; n--) _line('-   $n     |short $n'),
            _line('+        9|$right'),
          ]),
        ],
      );
      var pointers = 10;

      /// Scrolls sideways at [over] by [how]: a wheel, Shift + wheel, or a trackpad pan.
      Future<void> scrollAt(WidgetTester tester, Offset over, String how) async {
        if (how == 'trackpad') {
          final pointer = TestPointer(pointers++, PointerDeviceKind.trackpad);
          await tester.sendEventToBinding(pointer.panZoomStart(over));
          for (var i = 1; i <= 8; i++) {
            await tester.sendEventToBinding(pointer.panZoomUpdate(over, pan: Offset(-10.0 * i, 0)));
            await tester.pump();
          }
          await tester.sendEventToBinding(pointer.panZoomEnd());
          await tester.pump();
          return;
        }
        final pointer = TestPointer(pointers++, PointerDeviceKind.mouse);
        await tester.sendEventToBinding(pointer.hover(over));
        if (how == 'shift') {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendEventToBinding(pointer.scroll(const Offset(0, 30)));
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        } else {
          await tester.sendEventToBinding(pointer.scroll(const Offset(30, 0)));
        }
        await tester.pump();
      }

      testWidgets(
        'a wheel, Shift + wheel or trackpad pan over one half moves only that side\'s text; together both; the numbers '
        'stay',
        (tester) async {
          Offset at(String text) => tester.getTopLeft(find.text(text));
          for (final together in const [false, true]) {
            for (final bounded in const [true, false]) {
              for (final how in const ['wheel', 'shift', 'trackpad']) {
                for (final overRight in const [false, true]) {
                  final reason = 'together: $together, bounded: $bounded, $how, over the right half: $overRight';
                  await tester.pumpWidget(
                    _ZoomedDiff(
                      diff: long,
                      layout: DiffLayoutSetting.sideBySide,
                      bounded: bounded,
                      scrollTogether: together,
                    ),
                  );
                  final (Offset, Offset, Offset, Offset) before = (at(left), at(right), at('7'), at('9'));
                  final Rect body = tester.getRect(find.byType(ZsScrollArea));
                  final over = Offset(
                    body.left + body.width * (overRight ? .75 : .25),
                    tester.getCenter(find.text(left)).dy,
                  );
                  await scrollAt(tester, over, how);
                  final double movedLeft = before.$1.dx - at(left).dx;
                  final double movedRight = before.$2.dx - at(right).dx;
                  if (together) {
                    expect(movedLeft, greaterThan(0), reason: reason);
                    expect(movedRight, movedLeft, reason: reason);
                  } else {
                    expect(overRight ? movedRight : movedLeft, greaterThan(0), reason: reason);
                    expect(overRight ? movedLeft : movedRight, 0, reason: reason);
                  }
                  expect(at('7'), before.$3, reason: '$reason: the left number stays');
                  expect(at('9'), before.$4, reason: '$reason: the right number stays');
                  await tester.pumpWidget(const SizedBox.shrink());
                }
              }
            }
          }
        },
      );

      testWidgets('a wheel, Shift + wheel or trackpad pan over one half\'s scroll bar moves only that side', (
        tester,
      ) async {
        for (final how in const ['wheel', 'shift', 'trackpad']) {
          for (final overRight in const [false, true]) {
            await tester.pumpWidget(
              _ZoomedDiff(diff: long, layout: DiffLayoutSetting.sideBySide, scrollTogether: false),
            );
            final Rect body = tester.getRect(find.byType(ZsScrollArea));
            await scrollAt(tester, Offset(body.left + body.width * (overRight ? .75 : .25), body.bottom - 7), how);
            final double left = horizontalOf(tester).offset;
            final double right = rightOf(tester).offset;
            expect((left > 0, right > 0), (!overRight, overRight), reason: '$how, over the right half: $overRight');
            await tester.pumpWidget(const SizedBox.shrink());
          }
        }
      });

      testWidgets('each side scrolls as far as its own widest line: its end meets its clip edge; a side with no '
          'overflow does not scroll', (tester) async {
        final shortLeft = 'old ${'a' * 50}';
        final longRight = 'new ${'b' * 120}';
        FileDiff sides(String old) => _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[
              _line('-   7     |$old'),
              _line('-   8     |x'),
              _line('+        9|$longRight'),
              _line('+       10|y'),
            ]),
          ],
        );
        await tester.pumpWidget(
          _ZoomedDiff(diff: sides(shortLeft), layout: DiffLayoutSetting.sideBySide, scrollTogether: false),
        );
        final ScrollController leftScroll = horizontalOf(tester);
        final ScrollController rightScroll = rightOf(tester);
        expect(leftScroll.position.maxScrollExtent, greaterThan(0));
        expect(rightScroll.position.maxScrollExtent, greaterThan(leftScroll.position.maxScrollExtent + 100));
        double clipRight(String text) =>
            tester.getRect(find.ancestor(of: find.text(text), matching: find.byType(ClipRect)).first).right;
        leftScroll.jumpTo(leftScroll.position.maxScrollExtent);
        rightScroll.jumpTo(rightScroll.position.maxScrollExtent);
        await tester.pump();
        expect(tester.getRect(find.text(shortLeft)).right, closeTo(clipRight(shortLeft), 1), reason: 'the old side');
        expect(tester.getRect(find.text(longRight)).right, closeTo(clipRight(longRight), 1), reason: 'the new side');

        await tester.pumpWidget(
          _ZoomedDiff(diff: sides('z'), layout: DiffLayoutSetting.sideBySide, scrollTogether: false),
        );
        await tester.pump();
        expect(horizontalOf(tester).position.maxScrollExtent, 0, reason: 'short old lines: nothing to scroll');
        expect(rightOf(tester).position.maxScrollExtent, greaterThan(0));

        // The long new line in a second row, then a diff without that row: the new side's extent shrinks with it.
        Widget rows(List<HunkLine> lines) => _ZoomedDiff(
          diff: _file(hunks: <Hunk>[_hunk(lines)]),
          layout: DiffLayoutSetting.sideBySide,
          scrollTogether: false,
        );
        await tester.pumpWidget(
          rows(<HunkLine>[
            _line('-   7     |z'),
            _line('-   8     |x'),
            _line('+        9|y'),
            _line('+       10|$longRight'),
          ]),
        );
        await tester.pump();
        expect(rightOf(tester).position.maxScrollExtent, greaterThan(0));
        await tester.pumpWidget(rows(<HunkLine>[_line('-   7     |z'), _line('+        9|y')]));
        await tester.pump();
        expect(rightOf(tester).position.maxScrollExtent, 0, reason: 'its widest cell is gone');
      });

      testWidgets('together on moves the old side to the new side\'s offset, then both move; together off keeps both '
          'where they were', (tester) async {
        Offset at(String text) => tester.getTopLeft(find.text(text));
        Widget shown({required bool together}) =>
            _ZoomedDiff(diff: long, layout: DiffLayoutSetting.sideBySide, scrollTogether: together);
        await tester.pumpWidget(shown(together: false));
        final Offset leftHome = at(left);
        final Offset rightHome = at(right);
        rightOf(tester).jumpTo(120);
        await tester.pump();
        expect(at(left), leftHome);
        expect(at(right), rightHome - const Offset(120, 0));

        await tester.pumpWidget(shown(together: true));
        await tester.pump();
        expect(horizontalOf(tester).offset, 120);
        expect(at(left), leftHome - const Offset(120, 0), reason: 'the old side jumps to the new side');
        expect(at(right), rightHome - const Offset(120, 0));
        horizontalOf(tester).jumpTo(80);
        await tester.pump();
        expect(at(left), leftHome - const Offset(80, 0), reason: 'both move together');
        expect(at(right), rightHome - const Offset(80, 0));

        await tester.pumpWidget(shown(together: false));
        await tester.pump();
        expect((horizontalOf(tester).offset, rightOf(tester).offset), (80, 80));
        expect(at(left), leftHome - const Offset(80, 0), reason: 'both stay');
        expect(at(right), rightHome - const Offset(80, 0));
        rightOf(tester).jumpTo(100);
        await tester.pump();
        expect(at(left), leftHome - const Offset(80, 0), reason: 'apart again');
        expect(at(right), rightHome - const Offset(100, 0));
      });

      testWidgets(
        'together off at the end starts the narrower side at its own end, not past it, and the wider one at the end',
        (tester) async {
          final short = 'short ${'a' * 50}';
          final wide = 'wide ${'b' * 120}';
          double clipRight(String text) =>
              tester.getRect(find.ancestor(of: find.text(text), matching: find.byType(ClipRect)).first).right;
          for (final wideRight in const [true, false]) {
            final reason = wideRight ? 'widest text on the new side' : 'widest text on the old side';
            Widget shown({required bool together}) => _ZoomedDiff(
              diff: _file(
                hunks: <Hunk>[
                  _hunk(<HunkLine>[
                    _line('-   7     |${wideRight ? short : wide}'),
                    _line('+        9|${wideRight ? wide : short}'),
                  ]),
                ],
              ),
              layout: DiffLayoutSetting.sideBySide,
              scrollTogether: together,
            );
            await tester.pumpWidget(shown(together: true));
            final ScrollController both = horizontalOf(tester);
            both.jumpTo(both.position.maxScrollExtent);
            await tester.pump();
            final double end = both.offset;

            // No pump after the switch: its first frame already holds the narrower side inside its extent.
            await tester.pumpWidget(shown(together: false));
            final (ScrollPosition narrow, ScrollPosition wider) = wideRight
                ? (horizontalOf(tester).position, rightOf(tester).position)
                : (rightOf(tester).position, horizontalOf(tester).position);
            expect(narrow.maxScrollExtent, lessThan(end - 100), reason: '$reason: the narrower side reaches less far');
            expect(narrow.pixels, narrow.maxScrollExtent, reason: '$reason: the narrower side at its own end');
            expect(wider.pixels, end, reason: '$reason: the wider side stays at its end');
            expect(tester.getRect(find.text(short)).right, closeTo(clipRight(short), 1), reason: reason);
            expect(tester.getRect(find.text(wide)).right, closeTo(clipRight(wide), 1), reason: reason);
            expect(narrow.isScrollingNotifier.value, isFalse, reason: '$reason: no spring back');
            await tester.pumpAndSettle();
            expect((narrow.pixels, wider.pixels), (narrow.maxScrollExtent, end), reason: '$reason: settled');
            await tester.pumpWidget(const SizedBox.shrink());
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'with scroll bars always shown, a switch either way shows the bottom bar at once: the split bar apart, '
        'one bar together',
        (tester) async {
          // A horizontal thumb: a pill 6 high (the vertical one is at least 24 high).
          bool thumb(Symbol method, List<dynamic> arguments) =>
              method == #drawRRect && (arguments.first as RRect).height == 6;
          final Finder area = find.byType(ZsScrollArea);
          Widget shown({required bool together}) => ZsShellScope(
            shellTheme: const ShellTheme(
              brightness: Brightness.dark,
              accentColor: Color(0xFF0A84FF),
              scrollerStyle: ScrollerStyle.legacy,
            ),
            child: _ZoomedDiff(diff: long, layout: DiffLayoutSetting.sideBySide, scrollTogether: together),
          );
          for (final together in const [true, false, true]) {
            await tester.pumpWidget(shown(together: together));
            final reason = 'together: $together';
            final PaintPattern two = paints
              ..something(thumb)
              ..something(thumb);
            expect(area, paints..something(thumb), reason: reason);
            expect(area, together ? isNot(two) : two, reason: '$reason: ${together ? 'one bar' : 'the split bar'}');
          }
        },
      );

      testWidgets(
        'a selection drag held past the right edge scrolls only the side it started on',
        (tester) async {
          for (final startRight in const [true, false]) {
            await tester.pumpWidget(
              _ZoomedDiff(diff: long, layout: DiffLayoutSetting.sideBySide, scrollTogether: false),
            );
            final (ScrollController leftScroll, ScrollController rightScroll) = (horizontalOf(tester), rightOf(tester));
            final Rect body = tester.getRect(find.byType(ZsScrollArea));
            final RenderParagraph paragraph = tester.renderObject(
              find.descendant(of: find.text(startRight ? right : left), matching: find.byType(RichText)),
            );
            final TextBox glyph = paragraph
                .getBoxesForSelection(const TextSelection(baseOffset: 5, extentOffset: 6))
                .single;
            final Offset from = paragraph.localToGlobal(Offset(glyph.left + 1, (glyph.top + glyph.bottom) / 2));
            final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
            await tester.pump();
            await mouse.moveTo(from + const Offset(20, 0));
            await tester.pump();
            await mouse.moveTo(Offset(body.right + 30, from.dy));
            for (var i = 0; i < 20; i++) {
              await tester.pump(const Duration(milliseconds: 50));
            }
            final reason = startRight ? 'started on the new side' : 'started on the old side';
            expect((startRight ? rightScroll : leftScroll).offset, greaterThan(30), reason: reason);
            expect((startRight ? leftScroll : rightScroll).offset, 0, reason: '$reason: the other side stays');
            await mouse.up();
            await mouse.removePointer();
            await tester.pumpWidget(const SizedBox.shrink());
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'with the part gutter, a drag held down and right from the left cell\'s right padding keeps its start '
        'character while the left side and the rows scroll',
        (tester) async {
          String old(int n) => 'old $n ${'abcdefghij' * 9}';
          String young(int n) => 'new $n ${'klmnopqrst' * 9}';
          const rows = 40;
          // One part over all rows: picks show the part gutter.
          final FileDiff changed = _file(
            hunks: <Hunk>[
              Hunk(
                before: (start: 0, end: rows),
                after: (start: 0, end: rows),
                symbol: null,
                sections: const [HunkKey(oldStart: 0, oldCount: rows, newStart: 0, newCount: rows)],
                removed: rows,
                added: rows,
                lines: <HunkLine>[
                  for (var n = 1; n <= rows; n++) _line('-${'$n'.padLeft(4)}     |${old(n)}'),
                  for (var n = 1; n <= rows; n++) _line('+     ${'$n'.padLeft(4)}|${young(n)}'),
                ],
              ),
            ],
          );
          await tester.pumpWidget(
            _ZoomedDiff(
              diff: changed,
              layout: DiffLayoutSetting.sideBySide,
              scrollTogether: false,
              partPicked: (_) => false,
            ),
          );
          final (ScrollController leftScroll, ScrollController rightScroll) = (horizontalOf(tester), rightOf(tester));
          final Finder line = find.text(old(2));
          final RenderParagraph paragraph = tester.renderObject(
            find.descendant(of: line, matching: find.byType(RichText)),
          );
          Rect glyph(int index) {
            final TextBox box = paragraph
                .getBoxesForSelection(TextSelection(baseOffset: index, extentOffset: index + 1))
                .single;
            return Rect.fromPoints(
              paragraph.localToGlobal(Offset(box.left, box.top)),
              paragraph.localToGlobal(Offset(box.right, box.bottom)),
            );
          }

          final double clip = tester.getRect(find.ancestor(of: line, matching: find.byType(ClipRect)).first).right;
          expect(
            clip,
            greaterThan(tester.getRect(find.byType(DiffSelectionContent)).center.dx),
            reason: 'the gutter moves the left cell\'s padding past the middle',
          );
          // Scrolled so the first character past the clip is the last one shown, wholly.
          final int last = List<int>.generate(old(2).length, (i) => i).firstWhere((i) => glyph(i).right > clip);
          leftScroll.jumpTo(glyph(last).right - clip);
          await tester.pump();
          final Rect body = tester.getRect(find.byType(ZsScrollArea));
          final from = Offset(clip + 7, glyph(last).center.dy);
          final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
          addTearDown(mouse.removePointer);
          await tester.pump();
          await mouse.moveTo(from + const Offset(0, 20));
          await tester.pump();
          final double before = leftScroll.offset;
          await mouse.moveTo(Offset(body.right + 30, body.bottom + 30));
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 50));
          }
          expect(leftScroll.offset, greaterThan(before + 30), reason: 'the held drag scrolls the left side');
          expect(rightScroll.offset, 0, reason: 'the right side stays');
          expect(verticalOf(tester).offset, greaterThan(30), reason: 'and the rows down');
          await mouse.up();
          await tester.pump();
          final String copied = (await copy(tester)) ?? '';
          expect(copied, startsWith('${old(2).substring(last + 1)}\n${old(3)}\n'), reason: '"$copied"');
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets('a vertical wheel scrolls the lines down apart and together; a mode switch keeps the vertical '
          'offset', (
        tester,
      ) async {
        final FileDiff tall = _file(
          hunks: <Hunk>[
            _hunk(<HunkLine>[for (var n = 1; n <= 60; n++) _line(' ${'$n'.padLeft(4)} ${'$n'.padLeft(4)}|line $n')]),
          ],
        );
        for (final together in const [false, true]) {
          await tester.pumpWidget(
            _ZoomedDiff(diff: tall, layout: DiffLayoutSetting.sideBySide, scrollTogether: together),
          );
          final pointer = TestPointer(pointers++, PointerDeviceKind.mouse);
          await tester.sendEventToBinding(pointer.hover(tester.getCenter(find.byType(ZsScrollArea))));
          await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
          await tester.pump();
          expect(verticalOf(tester).offset, 120, reason: 'together: $together');
          await tester.pumpWidget(
            _ZoomedDiff(diff: tall, layout: DiffLayoutSetting.sideBySide, scrollTogether: !together),
          );
          await tester.pump();
          expect(verticalOf(tester).offset, 120, reason: 'together: $together, then ${!together}');
          await tester.pumpWidget(const SizedBox.shrink());
        }
      });

      testWidgets(
        'with the sides at different offsets, a drag, a double and a triple click in either cell copy that side\'s '
        'shown text',
        (tester) async {
          const letters = 'abcdefghijklmnopqrstuvwxyz0123456789';
          final text = '$letters${'.' * 80}';
          await tester.pumpWidget(
            _ZoomedDiff(
              diff: _file(
                hunks: <Hunk>[
                  _hunk(<HunkLine>[_line('    1    1|$text')]),
                ],
              ),
              layout: DiffLayoutSetting.sideBySide,
              scrollTogether: false,
            ),
          );
          final Finder leftLine = find.text(text).first;
          final Finder rightLine = find.text(text).last;
          Rect glyph(Finder line, int index) {
            final RenderParagraph paragraph = tester.renderObject(
              find.descendant(of: line, matching: find.byType(RichText)),
            );
            final TextBox box = paragraph
                .getBoxesForSelection(TextSelection(baseOffset: index, extentOffset: index + 1))
                .single;
            return Rect.fromPoints(
              paragraph.localToGlobal(Offset(box.left, box.top)),
              paragraph.localToGlobal(Offset(box.right, box.bottom)),
            );
          }

          Future<void> click(Offset at, int times) async {
            for (var i = 0; i < times; i++) {
              final TestGesture mouse = await tester.startGesture(at, kind: PointerDeviceKind.mouse);
              await mouse.up();
              await mouse.removePointer();
              await tester.pump(const Duration(milliseconds: 50));
            }
          }

          // Four characters of the old side out of view, twenty of the new side.
          horizontalOf(tester).jumpTo(glyph(leftLine, 4).left - glyph(leftLine, 0).left);
          rightOf(tester).jumpTo(glyph(rightLine, 20).left - glyph(rightLine, 0).left);
          await tester.pump();
          final double middle = glyph(leftLine, 5).center.dy;
          for (final (Finder line, int from) in <(Finder, int)>[(rightLine, 21), (leftLine, 5)]) {
            final reason = line == rightLine ? 'the new side' : 'the old side';
            await drag(
              tester,
              Offset(glyph(line, from).left + 1, middle),
              Offset(glyph(line, from + 5).right - 1, middle),
            );
            expect(await copy(tester), letters.substring(from, from + 6), reason: reason);
            await tester.pump(const Duration(seconds: 1));
            await click(Offset(glyph(line, from + 2).center.dx, middle), 2);
            expect(await copy(tester), letters, reason: '$reason: double click');
            await tester.pump(const Duration(seconds: 1));
            await click(Offset(glyph(line, from + 2).center.dx, middle), 3);
            expect(await copy(tester), text, reason: '$reason: triple click');
            await tester.pump(const Duration(seconds: 1));
          }
          // From the blank before the new side's text: the copy starts at its first character shown.
          final double shown = tester.getRect(find.ancestor(of: rightLine, matching: find.byType(ClipRect)).first).left;
          expect(glyph(rightLine, 20).left, closeTo(shown, .01));
          await drag(tester, Offset(shown - 7, middle), Offset(glyph(rightLine, 25).right - 1, middle));
          expect(await copy(tester), letters.substring(20, 26));
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );
    });

    group('pulled past the left end', () {
      const letters = 'abcdefghijklmnopqrstuvwxyz0123456789';
      final text = '$letters ${'.' * 80}';
      final removed = 'old$text';
      final added = 'new$text';
      final lines = <HunkLine>[_line('-   1     |$removed'), _line('+        3|$added'), _line('    2    4|$text')];
      FileDiff diffOf(List<HunkLine> lines) => _file(hunks: <Hunk>[_hunk(lines)]);
      const layouts = <(DiffLayoutSetting, bool)>[
        (DiffLayoutSetting.unified, true),
        (DiffLayoutSetting.sideBySide, true),
        (DiffLayoutSetting.sideBySide, false),
      ];

      /// Every long line's text, with the scroll that moves it.
      List<({Finder text, ScrollController scroll})> textsOf(WidgetTester tester) {
        final ZsScrollArea area = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea));
        final ScrollController left = area.horizontalController!;
        final ScrollController right = area.trailingHorizontalController ?? left;
        final sides = find.text(text).evaluate().length == 2;
        return <({Finder text, ScrollController scroll})>[
          (text: find.text(removed), scroll: left),
          (text: find.text(added), scroll: sides ? right : left),
          (text: find.text(text).first, scroll: left),
          if (sides) (text: find.text(text).last, scroll: right),
        ];
      }

      /// The middle of [line]'s text area.
      Offset areaOf(WidgetTester tester, Finder line) =>
          tester.getRect(find.ancestor(of: line, matching: find.byType(ClipRect)).first).center;

      /// Pulls right at [over] with two fingers, [by] more in each frame (left while negative), which stay on the
      /// trackpad; [inFrame] runs in each frame.
      Future<TestGesture> pull(WidgetTester tester, Offset over, {VoidCallback? inFrame, double by = 30}) async {
        // The tester's own pointer ids: a mouse press must not reuse the held fingers' id.
        final TestGesture fingers = await tester.createGesture(kind: PointerDeviceKind.trackpad);
        await fingers.panZoomStart(over);
        for (var i = 1; i <= 8; i++) {
          await fingers.panZoomUpdate(over, pan: Offset(by * i, 0));
          await tester.pump(const Duration(milliseconds: 16));
          inFrame?.call();
        }
        return fingers;
      }

      testWidgets(
        'the text follows the scroll in every frame, held and on its way back; the numbers stay, and apart the other '
        'side\'s text (every layout, pulled on either side)',
        (tester) async {
          // Every text's movement in every case is collected, so the failure names all of them.
          final failures = <String>[];
          for (final (DiffLayoutSetting layout, bool together) in layouts) {
            for (final overRight in const [false, true]) {
              await tester.pumpWidget(_ZoomedDiff(diff: diffOf(lines), layout: layout, scrollTogether: together));
              final List<({Finder text, ScrollController scroll})> texts = textsOf(tester);
              final ({Finder text, ScrollController scroll}) pulled = overRight ? texts[1] : texts.first;
              final places = <double>[for (final line in texts) tester.getRect(line.text).left];
              List<Rect> numbers() => <Rect>[
                for (final number in const ['1', '2', '3', '4']) tester.getRect(find.text(number)),
              ];
              final List<Rect> numbersBefore = numbers();
              final what = '$layout, together: $together, over the added line: $overRight';
              // The overscroll of each frame, and each text's movement.
              final frames = <double>[];
              void frame() {
                frames.add(-pulled.scroll.offset);
                for (var i = 0; i < texts.length; i++) {
                  final double offset = texts[i].scroll.offset;
                  final double moved = tester.getRect(texts[i].text).left - places[i];
                  if ((moved + offset).abs() > 1e-6) {
                    failures.add('$what, text $i: scroll/movement $offset/$moved');
                  }
                }
                expect(numbers(), numbersBefore, reason: what);
              }

              // The mouse pointer rests where the fingers pull.
              final Offset over = areaOf(tester, pulled.text);
              final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
              await mouse.addPointer(location: over);
              final TestGesture fingers = await pull(tester, over, inFrame: frame);
              expect(frames.last, greaterThan(30), reason: '$what: past the end');
              for (final line in texts) {
                if (line.scroll != pulled.scroll) {
                  expect(line.scroll.offset, 0, reason: '$what: the other side stays');
                }
              }
              await fingers.panZoomEnd();
              final int held = frames.length;
              while (pulled.scroll.offset != 0 && frames.length < 200) {
                await tester.pump(const Duration(milliseconds: 16));
                frame();
              }
              final List<double> back = frames.sublist(held);
              expect(pulled.scroll.offset, 0, reason: '$what: back at its place');
              expect(back.length, greaterThan(10), reason: '$what: no jump back: $back');
              expect(back, List<double>.of(back)..sort((a, b) => b.compareTo(a)), reason: '$what: always back');
              await mouse.removePointer();
              await tester.pumpWidget(const SizedBox.shrink());
            }
          }
          expect(failures, isEmpty);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'the gap beside the text has its line\'s color, and in the lines\' rows nothing changes outside the text areas '
        '(every layout)',
        (tester) async {
          const shot = ValueKey<String>('shot');
          Future<({ByteData bytes, int width})> capture() async {
            final ui.Image image = tester.renderObject<RenderRepaintBoundary>(find.byKey(shot)).toImageSync();
            final ByteData bytes = (await tester.runAsync<ByteData?>(image.toByteData))!;
            final int width = image.width;
            image.dispose();
            return (bytes: bytes, width: width);
          }

          int pixel(({ByteData bytes, int width}) shown, double x, double y) =>
              shown.bytes.getUint32((y.floor() * shown.width + x.floor()) * 4);

          for (final (DiffLayoutSetting layout, bool together) in layouts) {
            await tester.pumpWidget(
              RepaintBoundary(
                key: shot,
                child: _ZoomedDiff(diff: diffOf(lines), layout: layout, scrollTogether: together),
              ),
            );
            final List<({Finder text, ScrollController scroll})> texts = textsOf(tester);
            final ({ByteData bytes, int width}) before = await capture();
            // Apart, each side is pulled.
            for (final ({Finder text, ScrollController scroll}) line in together ? texts.take(1) : texts.take(2)) {
              await pull(tester, areaOf(tester, line.text));
            }
            final ({ByteData bytes, int width}) after = await capture();
            final areas = <Rect>[
              for (final line in texts)
                tester.getRect(find.ancestor(of: line.text, matching: find.byType(ClipRect)).first),
            ];
            final Rect body = tester.getRect(find.byType(ZsScrollArea));
            for (final (int i, Rect area) in areas.indexed) {
              final reason = '$layout, together: $together, text $i';
              final double gapEnd = tester.getRect(texts[i].text).left;
              expect(gapEnd, greaterThan(area.left + 30), reason: '$reason: a gap');
              // Right of the text area the row shows its own color alone.
              final int own = pixel(after, area.right + 4, area.center.dy);
              expect(
                pixel(after, gapEnd + 4, area.center.dy),
                isNot(own),
                reason: '$reason: the text shows beside the gap',
              );
              for (double y = area.top + 1; y < area.bottom - 1; y++) {
                for (double x = area.left + 1; x < gapEnd - 1; x++) {
                  expect(pixel(after, x, y), own, reason: '$reason: the gap at $x, $y');
                }
                for (double x = body.left; x < body.right; x++) {
                  if (!areas.any((area) => area.inflate(1).contains(Offset(x, y)))) {
                    expect(pixel(after, x, y), pixel(before, x, y), reason: '$reason: outside the texts at $x, $y');
                  }
                }
              }
            }
            await tester.pumpWidget(const SizedBox.shrink());
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a selection that starts there starts at the character under the pointer and keeps it once the text is back '
        '(every layout, on either side)',
        (tester) async {
          for (final (DiffLayoutSetting layout, bool together) in layouts) {
            for (final onRight in const [false, true]) {
              final what = '$layout, together: $together, on the added line: $onRight';
              Widget shown(List<HunkLine> lines) =>
                  _ZoomedDiff(diff: diffOf(lines), layout: layout, scrollTogether: together);
              await tester.pumpWidget(shown(lines));
              final ({Finder text, ScrollController scroll}) line = textsOf(tester)[onRight ? 1 : 0];
              final RenderParagraph paragraph = tester.renderObject(
                find.descendant(of: line.text, matching: find.byType(RichText)),
              );
              final Offset over = areaOf(tester, line.text);
              final double area = paragraph.localToGlobal(Offset.zero).dx;
              // Where each character stands at rest.
              final places = <({double left, double right})>[
                for (var i = 0; i < 8; i++)
                  for (final TextBox box in paragraph.getBoxesForSelection(
                    TextSelection(baseOffset: i, extentOffset: i + 1),
                  ))
                    (left: area + box.left, right: area + box.right),
              ];
              final content = onRight ? added : removed;
              final TestGesture fingers = await pull(tester, over);
              final double past = -line.scroll.offset;
              expect(past, greaterThan(30), reason: what);
              await drag(
                tester,
                Offset(places[3].left + past + 1, over.dy),
                Offset(places[7].right + past - 1, over.dy),
              );
              expect(line.scroll.offset, -past, reason: '$what: still held');
              expect(await copy(tester), content.substring(3, 8), reason: what);
              await fingers.panZoomEnd();
              await tester.pumpAndSettle();
              expect(line.scroll.offset, 0, reason: what);
              expect(await copy(tester), content.substring(3, 8), reason: '$what: the text is back');
              // A reload that adds a line puts the selection back by its characters.
              await tester.pumpWidget(shown(<HunkLine>[...lines, _line('    3    5|one more')]));
              await tester.pumpAndSettle();
              expect(await copy(tester), content.substring(3, 8), reason: '$what: a line more');

              // From the gap: the first character.
              final TestGesture again = await pull(tester, over);
              await drag(
                tester,
                Offset(area + 4, over.dy),
                Offset(places[5].right - line.scroll.offset - 1, over.dy),
              );
              expect(await copy(tester), content.substring(0, 6), reason: '$what: from the gap');
              // Back into the gap: the first character.
              await drag(tester, Offset(places[4].right - line.scroll.offset - 1, over.dy), Offset(area + 4, over.dy));
              expect(await copy(tester), content.substring(0, 5), reason: '$what: into the gap');

              // On the way back. No frame passes between the press and the release, so the text holds still meanwhile.
              await again.panZoomEnd();
              await tester.pump(const Duration(milliseconds: 16));
              await tester.pump(const Duration(milliseconds: 16));
              final double shift = -line.scroll.offset;
              expect(shift, greaterThan(30), reason: '$what: on the way back');
              final from = Offset(places[3].left + shift + 1, over.dy);
              final to = Offset(places[7].right + shift - 1, over.dy);
              final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
              for (var i = 1; i <= 4; i++) {
                await mouse.moveTo(Offset.lerp(from, to, i / 4)!);
              }
              await mouse.up();
              await mouse.removePointer();
              await tester.pumpAndSettle();
              expect(await copy(tester), content.substring(3, 8), reason: '$what: on the way back');
              await tester.pumpWidget(const SizedBox.shrink());
            }
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a double click in the gap, in the blank before it or on the line number selects the first word, at every width, '
        'zoomed to 110 % (every layout, on either side)',
        (tester) async {
          // Every case runs, so the failure names all of them.
          final failures = <String>[];
          for (final (DiffLayoutSetting layout, bool together) in layouts) {
            for (final onRight in const [false, true]) {
              // A width that does not divide evenly gives the places other rounding errors.
              for (var i = 0; i < 20; i++) {
                final double width = 420 + i * .31;
                await tester.pumpWidget(
                  _ZoomedDiff(
                    diff: diffOf(lines),
                    layout: layout,
                    scrollTogether: together,
                    zoom: 1.1,
                    width: width,
                  ),
                );
                final Finder line = textsOf(tester)[onRight ? 1 : 0].text;
                final Offset over = areaOf(tester, line);
                final double start = tester.getRect(line).left;
                final double number = tester.getCenter(find.text(onRight ? '3' : '1')).dx;
                final TestGesture fingers = await pull(tester, over);
                for (final (String where, double x) in [
                  ('in the gap', start + 4),
                  ('before it', start - 4),
                  ('on the number', number),
                ]) {
                  for (var click = 0; click < 2; click++) {
                    final TestGesture mouse = await tester.startGesture(
                      Offset(x, over.dy),
                      kind: PointerDeviceKind.mouse,
                    );
                    await mouse.up();
                    await mouse.removePointer();
                    await tester.pump(const Duration(milliseconds: 50));
                  }
                  final String? copied = await copy(tester);
                  if (copied != (onRight ? added : removed).split(' ').first) {
                    failures.add('$layout, together: $together, right: $onRight, $width wide, $where: "$copied"');
                  }
                  await tester.pump(const Duration(seconds: 1));
                }
                await fingers.panZoomEnd();
                await tester.pumpWidget(const SizedBox.shrink());
              }
            }
          }
          expect(failures, isEmpty);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a triple click in the blank before the text or on the line number selects the whole line, at rest and in the '
        'gap, at every width, zoomed to 110 % (every layout, on either side)',
        (tester) async {
          // Every case runs, so the failure names all of them.
          final failures = <String>[];
          for (final (DiffLayoutSetting layout, bool together) in layouts) {
            for (final onRight in const [false, true]) {
              // A width that does not divide evenly gives the places other rounding errors.
              for (final (int i, bool pulled) in [
                for (var i = 0; i < 20; i++) ...[(i, false), (i, true)],
              ]) {
                final double width = 420 + i * .31;
                await tester.pumpWidget(
                  _ZoomedDiff(
                    diff: diffOf(lines),
                    layout: layout,
                    scrollTogether: together,
                    zoom: 1.1,
                    width: width,
                  ),
                );
                final Finder line = textsOf(tester)[onRight ? 1 : 0].text;
                final Offset over = areaOf(tester, line);
                final double start = tester.getRect(line).left;
                final double number = tester.getCenter(find.text(onRight ? '3' : '1')).dx;
                final TestGesture? fingers = pulled ? await pull(tester, over) : null;
                for (final (String where, double x) in [
                  if (pulled) ('in the gap', start + 4),
                  ('before it', start - 4),
                  ('on the number', number),
                ]) {
                  for (var click = 0; click < 3; click++) {
                    final TestGesture mouse = await tester.startGesture(
                      Offset(x, over.dy),
                      kind: PointerDeviceKind.mouse,
                    );
                    await mouse.up();
                    await mouse.removePointer();
                    await tester.pump(const Duration(milliseconds: 50));
                  }
                  final String? copied = await copy(tester);
                  if (copied != (onRight ? added : removed)) {
                    failures.add(
                      '$layout, together: $together, right: $onRight, $width wide, pulled: $pulled, $where: "$copied"',
                    );
                  }
                  await tester.pump(const Duration(seconds: 1));
                }
                await fingers?.panZoomEnd();
                await tester.pumpWidget(const SizedBox.shrink());
              }
            }
          }
          expect(failures, isEmpty);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a press held still while the text moves under it, then dragged, selects from the character pressed, at either '
        'end, also when the drag started before (every layout, on either side)',
        (tester) async {
          // At the right end the lines' ends show, so they end with letters.
          String endingOf(String name) => '${'.' * 80} $name$letters';
          final ending = <HunkLine>[_line('-   1     |${endingOf('old')}'), _line('+        3|${endingOf('new')}')];
          // Every case runs, so the failure names all of them; that the text moved is a precondition, which stops it.
          final failures = <String>[];
          for (final (atRight, onBy) in const [(false, 1.0), (true, 1.0), (false, 8.0), (true, 8.0)]) {
            for (final (DiffLayoutSetting layout, bool together) in layouts) {
              for (final onRight in const [false, true]) {
                final what =
                    'right end: $atRight, moved on by $onBy, $layout, together: $together, on the added line: $onRight';
                await tester.pumpWidget(
                  _ZoomedDiff(diff: diffOf(atRight ? ending : lines), layout: layout, scrollTogether: together),
                );
                final String content = atRight ? endingOf(onRight ? 'new' : 'old') : (onRight ? added : removed);
                final Finder line = find.text(content);
                if (atRight) {
                  final ZsScrollArea area = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea));
                  for (final scroll in <ScrollController>[
                    area.horizontalController!,
                    ?area.trailingHorizontalController,
                  ]) {
                    scroll.jumpTo(scroll.position.maxScrollExtent);
                  }
                }
                // The lines register with the selection after the first frame.
                await tester.pump();
                final Offset over = areaOf(tester, line);
                final double rest = tester.getRect(line).left;
                final RenderParagraph paragraph = tester.renderObject(
                  find.descendant(of: line, matching: find.byType(RichText)),
                );
                double edgeOf(int offset) =>
                    paragraph.localToGlobal(paragraph.getOffsetForCaret(TextPosition(offset: offset), Rect.zero)).dx;
                // Five characters shown at rest: the press on the first, the drag to the last.
                final int first = atRight ? content.length - 8 : 3;
                final from = Offset(edgeOf(first) + 1, over.dy);
                final double end = edgeOf(first + 5) - 1;
                final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
                await tester.pump();
                // 1 px on stays within the drag slop; 8 px on starts the drag before the text moves.
                await mouse.moveBy(Offset(onBy, 0));
                await tester.pump();
                final TestGesture fingers = await pull(tester, over, by: atRight ? -30 : 30);
                final double moved = tester.getRect(line).left - rest;
                expect(moved.abs(), greaterThan(30), reason: '$what: the text moved');
                final to = Offset(end + moved, over.dy);
                for (var i = 1; i <= 4; i++) {
                  await mouse.moveTo(Offset.lerp(from, to, i / 4)!);
                  await tester.pump();
                }
                await mouse.up();
                await mouse.removePointer();
                await tester.pump();
                final String? copied = await copy(tester);
                if (copied != content.substring(first, first + 5)) {
                  failures.add('$what: "$copied"');
                }
                await fingers.panZoomEnd();
                await tester.pumpWidget(const SizedBox.shrink());
              }
            }
          }
          expect(failures, isEmpty);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a shift-drag from where the last click was, after the text scrolled, starts at the character there now',
        (tester) async {
          await tester.pumpWidget(_ZoomedDiff(diff: diffOf(lines), layout: DiffLayoutSetting.unified));
          await tester.pump();
          final Finder line = find.text(removed);
          final Offset over = areaOf(tester, line);
          final RenderParagraph paragraph = tester.renderObject(
            find.descendant(of: line, matching: find.byType(RichText)),
          );
          double edgeOf(int offset) =>
              paragraph.localToGlobal(paragraph.getOffsetForCaret(TextPosition(offset: offset), Rect.zero)).dx;
          final at = Offset(edgeOf(10) + 1, over.dy);
          final TestGesture click = await tester.startGesture(at, kind: PointerDeviceKind.mouse);
          await click.up();
          await click.removePointer();
          await tester.pump(const Duration(seconds: 1));
          // Three characters on: the fourteenth stands where the click was.
          tester.widget<ZsScrollArea>(find.byType(ZsScrollArea)).horizontalController!.jumpTo(edgeOf(13) - edgeOf(10));
          await tester.pump();
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await drag(tester, at, Offset(edgeOf(18) - 1, over.dy));
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          expect(await copy(tester), removed.substring(13, 18));
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'side by side, a press held still on the left cell\'s last character shown while the text moves it out of view, '
        'then dragged, selects on the left side (the sides together or apart)',
        (tester) async {
          // The right line differs from every part of the left one.
          final String other = '#' * removed.length;
          for (final together in const [true, false]) {
            await tester.pumpWidget(
              _ZoomedDiff(
                diff: diffOf(<HunkLine>[_line('-   1     |$removed'), _line('+        3|$other')]),
                layout: DiffLayoutSetting.sideBySide,
                scrollTogether: together,
              ),
            );
            await tester.pump();
            final Finder line = find.text(removed);
            final Offset over = areaOf(tester, line);
            final double clip = tester.getRect(find.ancestor(of: line, matching: find.byType(ClipRect)).first).right;
            final RenderParagraph paragraph = tester.renderObject(
              find.descendant(of: line, matching: find.byType(RichText)),
            );
            double edgeOf(int offset) =>
                paragraph.localToGlobal(paragraph.getOffsetForCaret(TextPosition(offset: offset), Rect.zero)).dx;
            // The last character wholly shown.
            var last = 0;
            while (edgeOf(last + 2) < clip - 1) {
              last++;
            }
            final from = Offset(edgeOf(last) + 1, over.dy);
            final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
            await tester.pump();
            await mouse.moveBy(const Offset(1, 0));
            await tester.pump();
            final TestGesture fingers = await pull(tester, over);
            expect(edgeOf(last), greaterThan(clip + 30), reason: 'together: $together: the character is out of view');
            final to = Offset(clip - 40, over.dy);
            for (var i = 1; i <= 4; i++) {
              await mouse.moveTo(Offset.lerp(from, to, i / 4)!);
              await tester.pump();
            }
            await mouse.up();
            await mouse.removePointer();
            await tester.pump();
            final String? copied = await copy(tester);
            expect(copied, isNotEmpty, reason: 'together: $together');
            expect(removed.contains(copied!), isTrue, reason: 'together: $together: "$copied"');
            await fingers.panZoomEnd();
            await tester.pumpWidget(const SizedBox.shrink());
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a diff whose lines all fit stays (every layout)',
        (tester) async {
          for (final (DiffLayoutSetting layout, bool together) in layouts) {
            await tester.pumpWidget(
              _ZoomedDiff(
                diff: diffOf(<HunkLine>[_line('-   7     |short')]),
                layout: layout,
                scrollTogether: together,
              ),
            );
            final Finder short = find.text('short');
            final Rect place = tester.getRect(short);
            final TestGesture fingers = await pull(
              tester,
              areaOf(tester, short),
              inFrame: () => expect(tester.getRect(short), place, reason: '$layout, together: $together'),
            );
            await fingers.panZoomEnd();
            await tester.pumpWidget(const SizedBox.shrink());
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );
    });

    group('a double or triple click selects only in the line under it', () {
      /// Every case of a test runs, and its failure names all [failures]; the matcher alone cuts a long list.
      void expectNone(List<String> failures) => expect(failures, isEmpty, reason: failures.join('\n'));

      const views = <_ClickView>[
        (layout: DiffLayoutSetting.unified, together: true, gutter: false, zoom: 1),
        (layout: DiffLayoutSetting.unified, together: true, gutter: true, zoom: 1.25),
        (layout: DiffLayoutSetting.sideBySide, together: true, gutter: false, zoom: 1),
        (layout: DiffLayoutSetting.sideBySide, together: true, gutter: true, zoom: 1.25),
        (layout: DiffLayoutSetting.sideBySide, together: false, gutter: false, zoom: 1.25),
        (layout: DiffLayoutSetting.sideBySide, together: false, gutter: true, zoom: 1),
      ];
      final List<_ClickView> sideBySide = views.where((view) => view.layout == DiffLayoutSetting.sideBySide).toList();

      String long(String name) => '$name ${'.' * 80}';

      /// [lines] in one hunk with one part: old lines 1 to 3 and new lines 4 to 6.
      FileDiff diffOf(List<HunkLine> lines) => _file(
        hunks: <Hunk>[
          Hunk(
            before: (start: 0, end: 9),
            after: (start: 0, end: 9),
            symbol: null,
            sections: const [HunkKey(oldStart: 0, oldCount: 3, newStart: 3, newCount: 3)],
            removed: 3,
            added: 3,
            lines: lines,
          ),
        ],
      );

      /// Removed, added and context lines, [old], [added] and [both] each between two long ones.
      FileDiff between(String old, String added, String both) => diffOf(<HunkLine>[
        _line('-   1     |${long('old above')}'),
        _line('-   2     |$old'),
        _line('-   3     |${long('old below')}'),
        _line('+        4|${long('new above')}'),
        _line('+        5|$added'),
        _line('+        6|${long('new below')}'),
        _line('    7    7|${long('both above')}'),
        _line('    8    8|$both'),
        _line('    9    9|${long('both below')}'),
      ]);

      /// Shows [diff] as [view] says: [anew], or in the view that is there. [inUndoTimeline] gives it its lines' height
      /// and the app's `MaterialApp`, whose overlay and texts the selection's own right-click menu needs.
      Future<void> show(
        WidgetTester tester,
        _ClickView view,
        FileDiff diff, {
        FileDiff? ignoring,
        DiffLineMenu? lineMenu,
        HunkLinesRead? readLines,
        bool wordMarks = true,
        bool anew = true,
        bool inUndoTimeline = false,
      }) async {
        if (anew) {
          await tester.pumpWidget(const SizedBox.shrink());
        }
        final Widget zoomed = _ZoomedDiff(
          diff: diff,
          ignoring: ignoring,
          lineMenu: lineMenu,
          readLines: readLines,
          wordMarks: wordMarks,
          layout: view.layout,
          scrollTogether: view.together,
          partPicked: view.gutter ? (_) => false : null,
          zoom: view.zoom,
          bounded: !inUndoTimeline,
        );
        await tester.pumpWidget(inUndoTimeline ? MaterialApp(home: zoomed) : zoomed);
        await tester.pump();
      }

      /// Scrolls the text [by]; with the sides apart, the [right] or else the left side, and the other one 9 px more.
      Future<void> scroll(WidgetTester tester, double by, {bool right = false}) async {
        final ZsScrollArea area = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea));
        final ScrollController? apart = area.trailingHorizontalController;
        area.horizontalController!.jumpTo(apart != null && right ? by + 9 : by);
        apart?.jumpTo(right ? by : by + 9);
        await tester.pump();
      }

      Finder cellOf(Finder text) => find.ancestor(of: text, matching: find.byType(DiffTextLead)).first;

      Rect slotOf(WidgetTester tester, Finder text) =>
          tester.getRect(find.ancestor(of: text, matching: find.byType(ClipRect)).first);

      /// The copy after [times] clicks at [at]; null where the clipboard keeps its text.
      Future<String?> copyAfter(WidgetTester tester, Offset at, int times) async {
        await click(tester, at, times);
        final String? copied = await copy(tester);
        await tester.pump(const Duration(seconds: 1));
        return copied;
      }

      /// A right-click at [at], held past the press timeout: a line menu takes a shorter click, and the selection never
      /// sees it.
      Future<void> rightClick(WidgetTester tester, Offset at) async {
        final TestGesture mouse = await tester.startGesture(
          at,
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryButton,
        );
        await tester.pump(const Duration(milliseconds: 150));
        await mouse.up();
        await mouse.removePointer();
        await tester.pumpAndSettle();
      }

      testWidgets(
        'side by side, a triple click right of a short right line beside a long left one selects the right line',
        (tester) async {
          final failures = <String>[];
          for (final view in sideBySide) {
            await show(
              tester,
              view,
              diffOf(<HunkLine>[_line('-   1     |${long('old')}'), _line('+        4|short words')]),
            );
            final Finder short = find.text('short words');
            final at = Offset(tester.getRect(cellOf(short)).right - 20, tester.getCenter(short).dy);
            expect(at.dx, greaterThan(tester.getRect(short).right + 10), reason: '$view');
            final String? copied = await copyAfter(tester, at, 3);
            if (copied != 'short words') {
              failures.add('$view: "$copied"');
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'right of a short line between two long ones, a triple click selects the line, a double click its last word '
        '(every layout, each cell)',
        (tester) async {
          final failures = <String>[];
          for (final view in views) {
            await show(tester, view, between('old one', 'new two', 'both();'));
            for (final (String content, String last) in const [
              ('old one', 'one'),
              ('new two', 'two'),
              ('both();', ';'),
            ]) {
              final Finder texts = find.text(content);
              for (var cell = 0; cell < texts.evaluate().length; cell++) {
                final Finder text = texts.at(cell);
                final Rect slot = slotOf(tester, text);
                final double middle = tester.getCenter(text).dy;
                // In the slot, and in the padding right of it.
                for (final x in <double>[slot.right - 8, slot.right + 4]) {
                  expect(x, greaterThan(tester.getRect(text).right + 10), reason: '$view, $content');
                  final String? line = await copyAfter(tester, Offset(x, middle), 3);
                  final String? word = await copyAfter(tester, Offset(x, middle), 2);
                  if (line != content || word != last) {
                    failures.add('$view, $content, cell $cell, at $x: line "$line", word "$word"');
                  }
                }
              }
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'right of a short changed line between two long ones, a triple click selects the line, unified its old and its '
        'new one, a double click its last word (every layout, each cell)',
        (tester) async {
          final failures = <String>[];
          for (final view in views) {
            await show(
              tester,
              view,
              diffOf(<HunkLine>[
                _line('    1    4|${long('above')}'),
                _line('~   2    5|a [-old -]{+new +}end'),
                _line('    3    6|${long('below')}'),
              ]),
            );
            for (final (String content, String whole)
                in view.layout == DiffLayoutSetting.unified
                    ? const [('a old new end', 'a old end\na new end')]
                    : const [('a old end', 'a old end'), ('a new end', 'a new end')]) {
              final Finder text = find.text(content);
              final Rect slot = slotOf(tester, text);
              final double middle = tester.getCenter(text).dy;
              for (final x in <double>[slot.right - 8, slot.right + 4]) {
                final String? line = await copyAfter(tester, Offset(x, middle), 3);
                final String? word = await copyAfter(tester, Offset(x, middle), 2);
                if (line != whole || word != 'end') {
                  failures.add('$view, $content, at $x: line "$line", word "$word"');
                }
              }
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'where a line\'s text is scrolled out of view, a triple click on its number or blank selects the line, a '
        'double click nothing (every layout, each cell)',
        (tester) async {
          final failures = <String>[];
          for (final view in views) {
            await show(tester, view, between('ab', 'cd', 'ef'));
            await scroll(tester, 60);
            for (final (String content, String number) in const [('ab', '2'), ('cd', '5'), ('ef', '8')]) {
              final Finder texts = find.text(content);
              for (var cell = 0; cell < texts.evaluate().length; cell++) {
                final Finder text = texts.at(cell);
                final Rect slot = slotOf(tester, text);
                expect(tester.getRect(text).right, lessThan(slot.left), reason: '$view, $content');
                final double middle = tester.getCenter(text).dy;
                final Offset onNumber = tester.getCenter(
                  find.descendant(of: cellOf(text), matching: find.text(number)).first,
                );
                for (final (String where, double x) in <(String, double)>[
                  ('number', onNumber.dx),
                  ('blank before the slot', slot.left - 4),
                  ('slot', slot.center.dx),
                  ('padding', slot.right + 4),
                ]) {
                  final String? line = await copyAfter(tester, Offset(x, middle), 3);
                  final String? word = await copyAfter(tester, Offset(x, middle), 2);
                  if (line != content || word != null) {
                    failures.add('$view, $content, cell $cell, $where: line "$line", word "$word"');
                  }
                }
              }
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'side by side, a double and a triple click on an empty cell select nothing, and the clipboard keeps its text; '
        'on the part gutter they select in the left cell beside it',
        (tester) async {
          final failures = <String>[];
          for (final view in sideBySide) {
            await show(
              tester,
              view,
              diffOf(<HunkLine>[
                _line('-   1     |${long('old')}'),
                _line('    7    7|between'),
                _line('-   2     |gone'),
                _line('    8    8|between'),
                _line('+        4|${long('new')}'),
                _line('    9    9|between'),
                _line('+        5|come'),
              ]),
            );
            for (final (String content, bool left) in <(String, bool)>[
              (long('old'), true),
              ('gone', true),
              (long('new'), false),
              ('come', false),
            ]) {
              final Finder text = find.text(content);
              final Rect row = tester.getRect(_rowOf(content, view.layout));
              final Rect cell = tester.getRect(cellOf(text));
              final double gutter = view.gutter ? 32 * view.zoom : 0;
              final ({double from, double to}) empty = left
                  ? (from: cell.right, to: row.right)
                  : (from: row.left + gutter, to: cell.left);
              expect(empty.to - empty.from, greaterThan(100), reason: '$view, $content');
              for (final x in <double>[empty.from + 4, (empty.from + empty.to) / 2, empty.to - 4]) {
                for (final times in const [2, 3]) {
                  final String? copied = await copyAfter(tester, Offset(x, cell.center.dy), times);
                  if (copied != null) {
                    failures.add('$view, beside ${content.substring(0, 4)}, at $x, $times clicks: "$copied"');
                  }
                }
              }
              if (view.gutter) {
                final onGutter = Offset(row.left + 4, cell.center.dy);
                final String? line = await copyAfter(tester, onGutter, 3);
                final String? word = await copyAfter(tester, onGutter, 2);
                if (line != (left ? content : null) || word != (left ? content.split(' ').first : null)) {
                  failures.add('$view, gutter of ${content.substring(0, 4)}: line "$line", word "$word"');
                }
              }
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a double and a triple click on a fold row, a gap row or below the last line select nothing, and the clipboard '
        'keeps its text (every layout)',
        (tester) async {
          FileDiff read(List<String> specs, {List<String> spaces = const <String>[]}) => FileDiff(
            path: 'src/main.rs',
            kind: FileChangeKind.modified,
            fromPath: null,
            binary: false,
            modeChange: false,
            sections: const <HunkKey>[HunkKey(oldStart: 1, oldCount: 1, newStart: 1, newCount: 1)],
            hunks: <Hunk>[
              Hunk(
                before: (start: 0, end: 3),
                after: (start: 0, end: 3),
                symbol: null,
                sections: const <HunkKey>[HunkKey(oldStart: 1, oldCount: 1, newStart: 1, newCount: 1)],
                removed: 1,
                added: 1,
                lines: <HunkLine>[for (final String spec in specs) _line(spec)],
              ),
            ],
            removed: 1,
            added: 1,
            fingerprint: spaces.isEmpty ? 'f' : 'w',
            whitespaceLines: <HunkLine>[for (final String spec in spaces) _line(spec)],
            leftLineCount: 20,
          );
          const spaces = '~   2    2|line x{+ +}';
          final above = '    1    1|${long('above')}';
          final below = '    3    3|${long('below')}';
          final failures = <String>[];
          for (final view in views) {
            await show(
              tester,
              view,
              read(<String>[above, spaces, below]),
              ignoring: read(<String>[above, below], spaces: const <String>[spaces]),
            );
            final Rect content = tester.getRect(find.byType(DiffSelectionContent));
            final Finder unchanged = find.byKey(const ValueKey<String>('inspector-unchanged-text'));
            for (final (String where, Offset at) in <(String, Offset)>[
              ('fold row', tester.getCenter(find.byKey(const ValueKey<String>('inspector-gap-text')))),
              ('gap row', tester.getCenter(unchanged)),
              ('gap row, right of its text', Offset(content.right - 10, tester.getCenter(unchanged).dy)),
              ('below the last line', Offset(content.center.dx - 40, content.bottom + 20)),
            ]) {
              for (final times in const [2, 3]) {
                final String? copied = await copyAfter(tester, at, times);
                if (copied != null) {
                  failures.add('$view, $where, $times clicks: "$copied"');
                }
              }
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a triple click on an empty line selects that line, a double click nothing (every layout, each cell)',
        (tester) async {
          final failures = <String>[];
          for (final view in views) {
            await show(tester, view, between('', '', ''));
            final Finder texts = find.text(emptyLineStandIn);
            expect(texts, findsNWidgets(view.layout == DiffLayoutSetting.unified ? 3 : 4), reason: '$view');
            for (var cell = 0; cell < texts.evaluate().length; cell++) {
              final Rect slot = slotOf(tester, texts.at(cell));
              for (final x in <double>[slot.left - 14, slot.left + 4, slot.right - 4]) {
                final at = Offset(x, slot.center.dy);
                final String? line = await copyAfter(tester, at, 3);
                final String? word = await copyAfter(tester, at, 2);
                if (line != '' || word != null) {
                  failures.add('$view, cell $cell, at $x: line "$line", word "$word"');
                }
              }
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'on the marker row under a line without its newline, a triple click selects the line, a double click its last '
        'word or, left of the text, the shown part of its first word (every layout, each cell)',
        (tester) async {
          final failures = <String>[];
          const letters = 'abcdefghijklmnopqrstuvwxyz';
          for (final view in views) {
            // Side by side, the last new line has its newline, so its cell is higher than its text.
            await show(
              tester,
              view,
              diffOf(<HunkLine>[
                _line('    7    7|${long('above')}'),
                _line('-   1     |$letters end', newline: false),
                _line('+        4|${letters.toUpperCase()} END'),
                _line('    8    8|${long('between')}'),
                _line('+        5|new last', newline: false),
              ]),
            );
            await scroll(tester, 0);
            final markers = <Rect>[
              for (var i = 0; i < 2; i++) tester.getRect(find.text(noNewlineMarker).at(i)),
            ];
            final sides = view.layout == DiffLayoutSetting.sideBySide;
            for (final (String content, double height) in <(String, double)>[
              ('$letters end', markers.first.center.dy),
              if (sides) ('${letters.toUpperCase()} END', markers.first.center.dy),
              ('new last', markers.last.center.dy),
            ]) {
              final Finder text = find.text(content);
              final right = content != '$letters end';
              await scroll(tester, 0, right: right);
              final double glyph = tester.getRect(text).width / content.length;
              final Rect slot = slotOf(tester, text);
              expect(height, greaterThan(slot.bottom), reason: '$view, $content');
              final String? line = await copyAfter(tester, Offset(slot.right + 4, height), 3);
              // Two characters out of view at the left.
              await scroll(tester, 2 * glyph / view.zoom, right: right);
              final String? first = await copyAfter(tester, Offset(slot.left - 4, height), 2);
              // The text's end in view.
              await scroll(tester, 0, right: right);
              final double past = math.max(0, tester.getRect(text).right - slot.right + glyph);
              await scroll(tester, past / view.zoom, right: right);
              final String? last = await copyAfter(tester, Offset(slot.right + 4, height), 2);
              final List<String> words = content.split(' ');
              if (line != content || first != words.first.substring(2) || last != words.last) {
                failures.add('$view, $content: line "$line", first "$first", last "$last"');
              }
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'side by side, a drag that goes on from a double click on an empty cell selects text of its side from the '
        'press',
        (tester) async {
          final failures = <String>[];
          for (final view in sideBySide) {
            await show(
              tester,
              view,
              diffOf(<HunkLine>[
                _line('    7    7|above'),
                _line('-   1     |gone'),
                _line('    8    8|middle words'),
                _line('+        4|come'),
                _line('    9    9|below words'),
              ]),
            );
            for (final (String beside, Finder to, String expected) in <(String, Finder, String)>[
              ('gone', find.text('below words').last, 'middle words\ncome\nbelow words'),
              ('come', find.text('below words').first, 'below words'),
            ]) {
              final Rect row = tester.getRect(_rowOf(beside, view.layout));
              final Rect cell = tester.getRect(cellOf(find.text(beside)));
              final press = Offset(beside == 'gone' ? (cell.right + row.right) / 2 : cell.left - 60, cell.center.dy);
              await click(tester, press, 1);
              await drag(tester, press, tester.getRect(to).centerRight - const Offset(2, 0));
              final String? copied = await copy(tester);
              await tester.pump(const Duration(seconds: 1));
              if (copied != expected) {
                failures.add('$view, from beside $beside: "$copied"');
              }
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a held right-click in a selection or where no word shows keeps the selection, one on a word or the number of '
        'another line selects only the word (every layout, each side)',
        (tester) async {
          final failures = <String>[];
          final FileDiff diff = diffOf(<HunkLine>[
            _line('    5    5|first'),
            _line('-   1     |gone'),
            _line('    6    6|'),
            _line('    7    7|third'),
            _line('    8    8|${long('last')}'),
            _line('    9    9|outside'),
          ]);
          for (final view in views) {
            final sides = view.layout == DiffLayoutSetting.sideBySide;
            for (final right in <bool>[false, if (sides) true]) {
              Finder on(String text, {bool other = false}) =>
                  right != other ? find.text(text).last : find.text(text).first;
              for (final where in <String>[
                'a text',
                'a text, pressed right of the first line',
                'an empty line',
                'a number',
                'a number, scrolled',
                'no line',
                'another line',
                'another line, its number',
                if (sides) 'another line, other side',
              ]) {
                await show(
                  tester,
                  view,
                  diff,
                  lineMenu: (_, _) => const <ZsMenuEntry>[ZsMenuItem(label: 'Line row')],
                );
                final bool past = where.contains('pressed');
                final Rect first = tester.getRect(on('first'));
                final Rect third = tester.getRect(on('third'));
                await drag(
                  tester,
                  past ? first.centerRight + const Offset(20, 0) : first.centerLeft + const Offset(1, 0),
                  third.centerRight + const Offset(4, 0),
                );
                final String? selected = await copy(tester);
                final body = '${right ? '' : 'gone\n'}\nthird';
                expect(selected, past ? endsWith(body) : 'first\n$body', reason: '$view, right: $right, $where');
                await tester.pump(const Duration(seconds: 1));
                if (where.contains('scrolled')) {
                  await scroll(tester, third.width / 'third'.length * 3 / view.zoom, right: right);
                }
                final Offset at = switch (where) {
                  'an empty line' => slotOf(tester, on(emptyLineStandIn)).center,
                  'a number' || 'a number, scrolled' => tester.getCenter(on('7')),
                  'no line' when sides => tester.getRect(_rowOf('gone', view.layout)).centerRight - const Offset(20, 0),
                  'no line' => tester.getRect(find.byType(DiffSelectionContent)).bottomCenter + const Offset(0, 20),
                  'another line' => tester.getCenter(on('outside')),
                  'another line, its number' => tester.getCenter(on('9')),
                  'another line, other side' => tester.getCenter(on('outside', other: true)),
                  _ => third.center,
                };
                await rightClick(tester, at);
                await tester.sendKeyEvent(LogicalKeyboardKey.escape);
                await tester.pumpAndSettle();
                final String? copied = await copy(tester);
                if (copied != (where.startsWith('another') ? 'outside' : selected)) {
                  failures.add('$view, right: $right, on $where: "$copied"');
                }
              }
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'without a line menu and with nothing selected, a right-click on a word or its line\'s number offers Copy for '
        'the word; where no word shows, the menu opens without Copy and nothing is selected (every layout)',
        (tester) async {
          final failures = <String>[];
          final FileDiff diff = diffOf(<HunkLine>[
            _line('    7    7|first words'),
            _line('-   1     |gone'),
            _line('    8    8|${long('last')}'),
          ]);
          for (final view in views) {
            for (final where in <String>[
              'a word',
              'a number',
              'a number, its text out of view',
              if (view.layout == DiffLayoutSetting.sideBySide) 'an empty cell',
            ]) {
              await show(tester, view, diff, inUndoTimeline: true);
              final Rect text = tester.getRect(find.text('first words').first);
              if (where.contains('out of view')) {
                await scroll(tester, text.width / view.zoom + 20);
              }
              await rightClick(tester, switch (where) {
                'a word' => text.centerLeft + const Offset(4, 0),
                'an empty cell' => tester.getRect(_rowOf('gone', view.layout)).centerRight - const Offset(20, 0),
                _ => tester.getCenter(find.text('7').first),
              });
              final bool offersCopy = find.text('Copy').evaluate().isNotEmpty;
              final bool opens = find.text('Select All').evaluate().isNotEmpty;
              final String? copied = await copy(tester);
              final bool onWord = where == 'a word' || where == 'a number';
              if (!opens || offersCopy != onWord || copied != (onWord ? 'first' : null)) {
                failures.add('$view, on $where: the menu opens: $opens, with Copy: $offersCopy, "$copied"');
              }
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a selection without text puts nothing on the clipboard: a click on a text, a drag from a line\'s end to the '
        'next line\'s start, and side by side one from right of a left line into the right cell (every layout)',
        (tester) async {
          final failures = <String>[];
          for (final view in views) {
            await show(
              tester,
              view,
              diffOf(<HunkLine>[_line('    7    7|first'), _line('    8    8|second')]),
            );
            final Rect first = tester.getRect(find.text('first').first);
            final Rect second = tester.getRect(find.text('second').first);
            for (final (String what, Offset from, Offset to) in <(String, Offset, Offset)>[
              ('click', first.center, first.center),
              ('line end to line start', first.centerRight + const Offset(2, 0), second.centerLeft),
              if (view.layout == DiffLayoutSetting.sideBySide)
                (
                  'left to right cell',
                  first.centerRight + const Offset(20, 0),
                  tester.getRect(find.text('first').last).centerRight,
                ),
            ]) {
              // In one move, as a fast pointer sends it.
              final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
              await tester.pump();
              await mouse.moveTo(to);
              await tester.pump();
              await mouse.up();
              await mouse.removePointer();
              await tester.pump();
              final String? copied = await copy(tester);
              await tester.pump(const Duration(seconds: 1));
              if (copied != null) {
                failures.add('$view, $what: "$copied"');
              }
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'beside a short conflict header between two long lines, a triple click selects the header, a double click '
        'what one on its last or first character selects (every layout)',
        (tester) async {
          const content = '<<<<<<< a side';
          final failures = <String>[];
          for (final view in views) {
            await show(
              tester,
              view,
              diffOf(<HunkLine>[
                _line('    7    7|${long('above')}'),
                _line('#         |$content'),
                _line('    8    8|${long('below')}'),
              ]),
            );
            final Rect text = tester.getRect(find.text(content));
            final Rect cell = tester.getRect(cellOf(find.text(content)));
            for (final x in <double>[text.left - 5, cell.center.dx - 6, cell.center.dx + 6, cell.right - 4]) {
              expect(x < text.left || x > text.right, isTrue, reason: '$view: $x lies beside the text');
              final at = Offset(x, text.center.dy);
              final String? line = await copyAfter(tester, at, 3);
              final String? word = await copyAfter(tester, at, 2);
              if (line != content || word != (x > text.right ? 'side' : '<')) {
                failures.add('$view, at $x: line "$line", word "$word"');
              }
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a drag that goes on from a double click beside a line just scrolled out of view selects none of its hidden '
        'characters (every layout, each side)',
        (tester) async {
          final failures = <String>[];
          for (final view in views) {
            for (final right in <bool>[false, if (view.layout == DiffLayoutSetting.sideBySide) true]) {
              await show(
                tester,
                view,
                diffOf(<HunkLine>[
                  _line('    7    7|${long('above')}'),
                  _line('    8    8|ab'),
                  _line('    9    9|next words'),
                ]),
              );
              Finder on(String text) => right ? find.text(text).last : find.text(text).first;
              await scroll(tester, 0, right: right);
              final Rect slot = slotOf(tester, on('ab'));
              final double glyph = tester.getRect(on('ab')).width / 2;
              await scroll(tester, (tester.getRect(on('ab')).right - slot.left + 1) / view.zoom, right: right);
              expect(tester.getRect(on('ab')).right, closeTo(slot.left - 1, .01), reason: '$view');
              // Over the left half of the hidden `b`, in the 8 px blank: a drag from the number selects nothing.
              final press = Offset(slot.left - 1 - .55 * glyph, slot.center.dy);
              await click(tester, press, 1);
              await drag(tester, press, tester.getRect(on('next words')).centerRight - const Offset(2, 0));
              final String? copied = await copy(tester);
              if (copied != 'next words') {
                failures.add('$view, right: $right: "$copied"');
              }
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a drag to the next line that goes on from right of a short line starts in that line: by word from a double '
        'click, by line from a triple click (every layout, each side)',
        (tester) async {
          final failures = <String>[];
          for (final view in views) {
            await show(
              tester,
              view,
              diffOf(<HunkLine>[
                _line('    7    7|${long('above')}'),
                _line('    8    8|short one'),
                _line('    9    9|next words'),
              ]),
            );
            for (final right in <bool>[false, if (view.layout == DiffLayoutSetting.sideBySide) true]) {
              Finder on(String text) => right ? find.text(text).last : find.text(text).first;
              final Rect short = tester.getRect(on('short one'));
              final press = Offset(slotOf(tester, on('short one')).right - 4, short.center.dy);
              final Offset to = tester.getRect(on('next words')).centerLeft + const Offset(10, 0);
              for (final (int times, String expected) in const [(2, 'one\nnext'), (3, 'short one\nnext words')]) {
                await click(tester, press, times - 1);
                await drag(tester, press, to);
                final String? copied = await copy(tester);
                await tester.pump(const Duration(seconds: 1));
                if (copied != expected) {
                  failures.add('$view, right: $right, $times clicks: "$copied"');
                }
              }
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a line in full view, selected by a triple click, stays selected when the diff gets one more line (every '
        'layout, each cell)',
        (tester) async {
          final failures = <String>[];
          final lines = <HunkLine>[
            _line('-   1     |old one'),
            _line('+        4|new two'),
            _line('    7    7|in both'),
          ];
          for (final view in views) {
            for (final content in const ['old one', 'new two', 'in both']) {
              final cells = content == 'in both' && view.layout == DiffLayoutSetting.sideBySide ? 2 : 1;
              for (var cell = 0; cell < cells; cell++) {
                await show(tester, view, diffOf(lines));
                final Finder text = find.text(content).at(cell);
                await click(tester, Offset(slotOf(tester, text).right - 4, tester.getCenter(text).dy), 3);
                await show(tester, view, diffOf(<HunkLine>[...lines, _line('    8    8|more')]), anew: false);
                expect(find.text('more'), findsWidgets, reason: '$view');
                final String? copied = await copy(tester);
                if (copied != content) {
                  failures.add('$view, $content, cell $cell: "$copied"');
                }
              }
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets(
        'a double click on the mode note selects the word under it, right of the note its last word, a triple click the '
        'note (every layout)',
        (tester) async {
          final failures = <String>[];
          for (final view in views) {
            await show(
              tester,
              view,
              _file(
                modeChange: true,
                hunks: <Hunk>[
                  _hunk(<HunkLine>[_line('    7    7|${long('first')}')]),
                ],
              ),
            );
            const note = 'Executable bit changed';
            final RenderParagraph paragraph = tester.renderObject(
              find.descendant(of: find.text(note), matching: find.byType(RichText)),
            );
            Rect rectOf(String word) {
              final int start = note.indexOf(word);
              final TextBox box = paragraph
                  .getBoxesForSelection(TextSelection(baseOffset: start, extentOffset: start + word.length))
                  .first;
              return MatrixUtils.transformRect(paragraph.getTransformTo(null), box.toRect());
            }

            final Rect last = rectOf('changed');
            final double edge = tester.getRect(find.byType(DiffSelectionContent)).right;
            for (final (String expected, Offset at) in <(String, Offset)>[
              for (final String word in note.split(' ')) (word, rectOf(word).center),
              // In the note's box, and in the padding right of it.
              ('changed', last.centerRight + const Offset(30, 0)),
              ('changed', Offset(edge - 4, last.center.dy)),
            ]) {
              final String? word = await copyAfter(tester, at, 2);
              final String? line = await copyAfter(tester, at, 3);
              if (word != expected || line != note) {
                failures.add('$view, on $expected at ${at.dx}: word "$word", line "$line"');
              }
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      /// Which of [texts] show a selection.
      List<int> markedIn(WidgetTester tester, Finder texts) {
        final List<RenderParagraph> paragraphs = tester
            .renderObjectList<RenderParagraph>(find.descendant(of: texts, matching: find.byType(RichText)))
            .toList();
        return <int>[
          for (final (int i, RenderParagraph paragraph) in paragraphs.indexed)
            if (paragraph.selections.any((s) => !s.isCollapsed) && paragraph.selectionColor!.a > 0) i,
        ];
      }

      /// The left edge of [text]'s character at [offset], at the text's middle height.
      Offset beforeCharacter(WidgetTester tester, Finder text, int offset) {
        final Rect rect = tester.getRect(text);
        final Text(:String? data, :InlineSpan? textSpan) = tester.widget<Text>(text);
        final int length = (data ?? textSpan!.toPlainText()).length;
        return Offset(rect.left + rect.width / length * offset, rect.center.dy);
      }

      group('when the lines change,', () {
        /// [texts] as lines without a change.
        List<HunkLine> inBoth(List<String> texts) => <HunkLine>[
          for (final (int i, String text) in texts.indexed)
            _line(' ${'${i + 1}'.padLeft(4)} ${'${i + 1}'.padLeft(4)}|$text'),
        ];

        testWidgets(
          'a drag from the line above or below into a text written from right to left keeps its characters when a line '
          'comes above (every layout)',
          (tester) async {
            final failures = <String>[];
            const rightToLeft = 'אבג דהו';
            const lines = <String>['first words', rightToLeft, 'last words'];
            for (final view in views) {
              for (final from in const ['first words', 'last words']) {
                for (var at = 1; at < rightToLeft.length; at++) {
                  await show(tester, view, diffOf(inBoth(lines)));
                  // The left side: on the right one Flutter does not select into such a text.
                  await drag(
                    tester,
                    beforeCharacter(tester, find.text(from).first, 3),
                    beforeCharacter(tester, find.text(rightToLeft).first, at),
                  );
                  final String? before = await copy(tester);
                  expect(before, isNotNull, reason: '$view, from $from to $at');
                  await show(tester, view, diffOf(inBoth(const ['new', ...lines])), anew: false);
                  final String? copied = await copy(tester);
                  if (copied != before) {
                    failures.add('$view, from $from to $at: "$copied" instead of "$before"');
                  }
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'in a text of both writing directions, or with a zero-width space inside, a selection keeps its characters or '
          'goes when a line comes above, and never takes other ones',
          (tester) async {
            final failures = <String>[];
            var gone = 0;
            for (final text in const ['abc אבג def', 'ab\u{200B}cd']) {
              final lines = <String>['first words', text, 'last words'];
              for (var at = 0; at < text.length; at++) {
                for (final from in const ['a double click', 'first words', 'last words']) {
                  await show(tester, views.first, diffOf(inBoth(lines)));
                  final Offset to = beforeCharacter(tester, find.text(text), at);
                  if (from == 'a double click') {
                    await click(tester, to, 2);
                  } else {
                    await drag(tester, beforeCharacter(tester, find.text(from), 3), to);
                  }
                  final String? before = await copy(tester);
                  expect(before, isNotNull, reason: '$from, at $at of "$text"');
                  await show(tester, views.first, diffOf(inBoth(<String>['new', ...lines])), anew: false);
                  final String? copied = await copy(tester);
                  if (copied == null) {
                    gone++;
                  } else if (copied != before) {
                    failures.add('$from, at $at of "$text": "$copied" instead of "$before"');
                  }
                }
              }
            }
            expectNone(failures);
            expect(gone, greaterThan(0), reason: 'some of these characters have no point of their own');
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'a selection that a drag down ended on an empty line, and one that a drag up took over it, stays when a line '
          'comes above, at every zoom (every layout)',
          (tester) async {
            final failures = <String>[];
            for (final base in views) {
              for (final zoom in <double>[base.zoom, 0.9, 1.1]) {
                final _ClickView view = (
                  layout: base.layout,
                  together: base.together,
                  gutter: base.gutter,
                  zoom: zoom,
                );
                for (final (String from, String to, String expected) in const [
                  ('first words', emptyLineStandIn, 'st words\n'),
                  ('last words', 'first words', 'st words\n\nlas'),
                ]) {
                  // The rounding of a place in the window differs from row to row.
                  for (var above = 0; above < 4; above++) {
                    final lines = <String>[
                      for (var n = 0; n < above; n++) 'line $n',
                      'first words',
                      '',
                      'last words',
                    ];
                    await show(tester, view, diffOf(inBoth(lines)));
                    final Finder end = find.text(to).first;
                    await drag(
                      tester,
                      beforeCharacter(tester, find.text(from).first, 3),
                      to == emptyLineStandIn
                          ? tester.getCenter(end) + const Offset(3, 0)
                          : beforeCharacter(tester, end, 3),
                    );
                    expect(await copy(tester), expected, reason: '$view, from $from, $above lines above');
                    await show(tester, view, diffOf(inBoth(<String>['new', ...lines])), anew: false);
                    final String? copied = await copy(tester);
                    if (copied != expected) {
                      failures.add('$view, from $from, $above lines above: "$copied"');
                    }
                  }
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'a drag held past the bottom edge while a line comes above scrolls on from the character it started at (every '
          'layout, each side)',
          (tester) async {
            final failures = <String>[];
            final lines = <String>['first words', for (var n = 2; n <= 80; n++) 'line $n'];
            for (final view in views) {
              for (var side = 0; side < (view.layout == DiffLayoutSetting.sideBySide ? 2 : 1); side++) {
                await show(tester, view, diffOf(inBoth(lines)));
                final ZsScrollArea area = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea));
                final Offset from = beforeCharacter(tester, find.text('first words').at(side), 2);
                final TestGesture mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
                await tester.pump();
                await mouse.moveTo(from + const Offset(10, 40));
                await tester.pump();
                await mouse.moveTo(Offset(from.dx + 10, tester.getRect(find.byType(ZsScrollArea)).bottom + 10));
                Future<void> hold() async {
                  for (var n = 0; n < 5; n++) {
                    await tester.pump(const Duration(milliseconds: 50));
                  }
                }

                await hold();
                final double before = area.controller!.offset;
                expect(before, greaterThan(0), reason: '$view');
                await show(tester, view, diffOf(inBoth(<String>['new', ...lines])), anew: false);
                await hold();
                final double after = area.controller!.offset;
                await mouse.up();
                await mouse.removePointer();
                await tester.pump();
                final Object? error = tester.takeException();
                final String? copied = await copy(tester);
                if (error != null || after <= before || copied == null || !copied.startsWith('rst words\nline 2\n')) {
                  final String? start = copied?.substring(0, math.min(30, copied.length));
                  failures.add('$view, side $side: "$start", scrolled from $before to $after, $error');
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'a word or line selected by a click stays selected while the part gutter goes and comes back with the new '
          'lines (every layout, each side)',
          (tester) async {
            final failures = <String>[];
            const lines = <String>['above', 'some short words', 'below'];
            for (final base in views) {
              _ClickView view({required bool gutter}) =>
                  (layout: base.layout, together: base.together, gutter: gutter, zoom: base.zoom);
              for (var side = 0; side < (base.layout == DiffLayoutSetting.sideBySide ? 2 : 1); side++) {
                for (final (int times, String expected) in const [(2, 'short'), (3, 'some short words')]) {
                  await show(tester, view(gutter: true), diffOf(inBoth(lines)));
                  await click(tester, beforeCharacter(tester, find.text('some short words').at(side), 7), times);
                  expect(await copy(tester), expected, reason: '$base');
                  // A reload takes the gutter from the old diff first.
                  await show(tester, view(gutter: false), diffOf(inBoth(lines)), anew: false);
                  final String? old = await copy(tester);
                  await show(tester, view(gutter: true), diffOf(inBoth(const ['new', ...lines])), anew: false);
                  final String? copied = await copy(tester);
                  if (old != expected || copied != expected) {
                    failures.add('$base, side $side, $times clicks: "$old", then "$copied"');
                  }
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'a ⇧-click selects from the character clicked before a line came above, and ⌘A takes in a line that comes in '
          'the middle (every layout, each side)',
          (tester) async {
            final failures = <String>[];
            const lines = <String>['first words', 'middle', 'last words'];
            for (final view in views) {
              for (var side = 0; side < (view.layout == DiffLayoutSetting.sideBySide ? 2 : 1); side++) {
                await show(tester, view, diffOf(inBoth(lines)));
                await click(tester, beforeCharacter(tester, find.text('first words').at(side), 2), 1);
                await show(tester, view, diffOf(inBoth(const ['new', ...lines])), anew: false);
                // Later than a double click.
                await tester.pump(const Duration(seconds: 1));
                await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
                await click(tester, beforeCharacter(tester, find.text('last words').at(side), 4), 1);
                await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
                final String? extended = await copy(tester);

                await show(tester, view, diffOf(inBoth(lines)));
                await click(tester, tester.getCenter(find.text('first words').at(side)), 1);
                await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
                await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
                await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
                await tester.pump();
                expect(await copy(tester), 'first words\nmiddle\nlast words', reason: '$view');
                const more = <String>['first words', 'middle', 'inserted', 'last words'];
                await show(tester, view, diffOf(inBoth(more)), anew: false);
                final String? all = await copy(tester);
                if (extended != 'rst words\nmiddle\nlast' || all != more.join('\n')) {
                  failures.add('$view, side $side: ⇧-click "$extended", ⌘A "$all"');
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'unified, selected changed rows copy by the block they are in now, one row longer or with another row in it',
          (tester) async {
            final failures = <String>[];
            HunkLine row(int n, String name) => _line('~   $n    $n|$name [-old-]{+new+}');
            final HunkLine above = _line('    1    1|above');
            final HunkLine below = _line('    9    9|below');
            for (final _ClickView view in views.where((view) => view.layout == DiffLayoutSetting.unified)) {
              for (final (List<String> rows, List<String> now, String before, String expected) in const [
                (
                  ['one', 'two'],
                  ['one', 'two', 'three'],
                  'one old\ntwo old\none new\ntwo new',
                  'one old\none new\ntwo old\ntwo new',
                ),
                (
                  ['one', 'two', 'three'],
                  ['one', 'other', 'three'],
                  'one old\ntwo old\nthree old\none new\ntwo new\nthree new',
                  'one old\nother old\nthree old\none new\nother new\nthree new',
                ),
              ]) {
                FileDiff blockOf(List<String> names) => diffOf(<HunkLine>[
                  above,
                  for (final (int i, String name) in names.indexed) row(i + 2, name),
                  below,
                ]);
                await show(tester, view, blockOf(rows));
                final Rect last = tester.getRect(find.text('${rows.last} oldnew'));
                await drag(
                  tester,
                  beforeCharacter(tester, find.text('${rows.first} oldnew'), 0) + const Offset(1, 0),
                  last.centerRight - const Offset(1, 0),
                );
                expect(await copy(tester), before, reason: '$view, $rows');
                await show(tester, view, blockOf(now), anew: false);
                final String? copied = await copy(tester);
                if (copied != expected) {
                  failures.add('$view, $rows to $now: "$copied"');
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'a selection holds what lies between its ends now: a line there that changes, and one that goes (every '
          'layout, each side)',
          (tester) async {
            final failures = <String>[];
            const lines = <String>['first words', 'middle', 'other', 'last words'];
            for (final view in views) {
              for (var side = 0; side < (view.layout == DiffLayoutSetting.sideBySide ? 2 : 1); side++) {
                for (final (List<String> now, String expected) in const [
                  (['first words', 'changed', 'other', 'last words'], 'rst words\nchanged\nother\nlas'),
                  (['first words', 'other', 'last words'], 'rst words\nother\nlas'),
                ]) {
                  await show(tester, view, diffOf(inBoth(lines)));
                  await drag(
                    tester,
                    beforeCharacter(tester, find.text('first words').at(side), 2),
                    beforeCharacter(tester, find.text('last words').at(side), 3),
                  );
                  expect(await copy(tester), 'rst words\nmiddle\nother\nlas', reason: '$view');
                  await show(tester, view, diffOf(inBoth(now)), anew: false);
                  final String? copied = await copy(tester);
                  if (copied != expected) {
                    failures.add('$view, side $side, now $now: "$copied"');
                  }
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'the word or line selected by a click stays selected in a text written from right to left, with a tab, with '
          'spaces at its end and with characters of several code units',
          (tester) async {
            final failures = <String>[];
            for (final text in const ['אבג דהו', 'a\tb c', 'end   ', 'e\u{301}a 👩‍👩‍👧 b']) {
              for (var at = 0; at <= text.length; at++) {
                for (final times in const [2, 3]) {
                  await show(tester, views.first, diffOf(inBoth(<String>['above', text, 'below'])));
                  await click(tester, beforeCharacter(tester, find.text(text), at), times);
                  final String? before = await copy(tester);
                  expect(before, isNotNull, reason: '$times clicks before character $at of "$text"');
                  await show(tester, views.first, diffOf(inBoth(<String>['new', 'above', text, 'below'])), anew: false);
                  final String? copied = await copy(tester);
                  if (copied != before) {
                    failures.add('$times clicks before character $at of "$text": "$copied" instead of "$before"');
                  }
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'a line selected by a triple click stays selected while the number columns get wider (every layout, each cell)',
          (tester) async {
            final failures = <String>[];
            final lines = <HunkLine>[
              _line('-   1     |old one'),
              _line('+        4|new two'),
              _line('    7    7|short'),
            ];
            for (final view in views) {
              for (final content in const ['old one', 'new two', 'short']) {
                final cells = content == 'short' && view.layout == DiffLayoutSetting.sideBySide ? 2 : 1;
                for (var cell = 0; cell < cells; cell++) {
                  await show(tester, view, diffOf(lines));
                  final Finder text = find.text(content).at(cell);
                  final double left = tester.getRect(text).left;
                  await click(tester, tester.getCenter(text), 3);
                  await show(tester, view, diffOf(<HunkLine>[...lines, _line('   10   10|more')]), anew: false);
                  expect(tester.getRect(text).left, greaterThan(left), reason: '$view: wider numbers');
                  final String? copied = await copy(tester);
                  if (copied != content) {
                    failures.add('$view, $content, cell $cell: "$copied"');
                  }
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'a long line selected by a triple click stays selected whole, scrolled sideways or not, and its side alone '
          'shows the selection (every layout)',
          (tester) async {
            final failures = <String>[];
            final lines = <HunkLine>[
              _line('-   1     |${long('old')}'),
              _line('+        4|${long('new')}'),
              _line('    7    7|in both'),
            ];
            for (final view in views) {
              final sides = view.layout == DiffLayoutSetting.sideBySide;
              for (final (String content, bool right) in <(String, bool)>[(long('old'), false), (long('new'), true)]) {
                for (final by in const <double>[0, 80]) {
                  await show(tester, view, diffOf(lines));
                  await scroll(tester, by, right: right);
                  final Finder text = find.text(content);
                  final double middle = tester.getRect(find.byType(DiffSelectionContent)).center.dx;
                  if (sides && right && by > 0) {
                    expect(tester.getRect(text).left, lessThan(middle), reason: '$view: the text starts left');
                  }
                  if (sides && !right) {
                    expect(tester.getRect(text).right, greaterThan(middle + 50), reason: '$view: the text runs on');
                  }
                  await click(tester, slotOf(tester, text).center, 3);
                  final more = <HunkLine>[...lines, _line('    8    8|more')];
                  await show(tester, view, diffOf(more), anew: false);
                  final marked = <String>[
                    for (final String shown in <String>[long('old'), long('new'), 'in both', 'more'])
                      for (final int cell in markedIn(tester, find.text(shown))) '${shown.substring(0, 4)}$cell',
                  ];
                  final String? copied = await copy(tester);
                  if (copied != content || '$marked' != '[${content.substring(0, 4)}0]') {
                    failures.add('$view, $content, scrolled by $by: "$copied", marked $marked');
                  }
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'a line selected by a triple click on its number stays selected while its text is scrolled out of view (every '
          'layout, each cell)',
          (tester) async {
            final failures = <String>[];
            final FileDiff diff = between('ab', 'cd', 'ef');
            for (final view in views) {
              for (final (String content, String number) in const [('ab', '2'), ('cd', '5'), ('ef', '8')]) {
                final cells = content == 'ef' && view.layout == DiffLayoutSetting.sideBySide ? 2 : 1;
                for (var cell = 0; cell < cells; cell++) {
                  await show(tester, view, diff);
                  await scroll(tester, 60);
                  final Finder text = find.text(content).at(cell);
                  expect(tester.getRect(text).right, lessThan(slotOf(tester, text).left), reason: '$view, $content');
                  final Finder onNumber = find.descendant(of: cellOf(text), matching: find.text(number)).first;
                  await click(tester, tester.getCenter(onNumber), 3);
                  final more = <HunkLine>[...diff.hunks.single.lines, _line('   10   10|more')];
                  await show(tester, view, diffOf(more), anew: false);
                  final String? copied = await copy(tester);
                  if (copied != content) {
                    failures.add('$view, $content, cell $cell: "$copied"');
                  }
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'a word and a line stay selected when a line comes above them, also between lines with the same text, and an '
          'empty line (every layout, each side)',
          (tester) async {
            final failures = <String>[];
            final lines = <HunkLine>[
              _line('    1    1|same words here'),
              _line('    2    2|'),
              _line('    3    3|same words here'),
              _line('    4    4|'),
              _line('    5    5|same words here'),
              _line('    6    6|'),
            ];
            for (final view in views) {
              final sides = view.layout == DiffLayoutSetting.sideBySide ? 2 : 1;
              for (var side = 0; side < sides; side++) {
                for (final (String what, String shown, int times, String expected) in const [
                  ('word', 'same words here', 2, 'words'),
                  ('line', 'same words here', 3, 'same words here'),
                  ('empty line', emptyLineStandIn, 3, ''),
                ]) {
                  await show(tester, view, diffOf(lines));
                  // The second of three.
                  final int cell = sides + side;
                  final Finder texts = find.text(shown);
                  expect(texts, findsNWidgets(3 * sides), reason: '$view, $what');
                  await click(
                    tester,
                    shown == emptyLineStandIn
                        ? slotOf(tester, texts.at(cell)).center
                        : beforeCharacter(tester, texts.at(cell), 7),
                    times,
                  );
                  expect(await copy(tester), expected, reason: '$view, $what');
                  await show(tester, view, diffOf(<HunkLine>[_line('+        9|above'), ...lines]), anew: false);
                  final String? copied = await copy(tester);
                  final List<int> marked = markedIn(tester, texts);
                  if (copied != expected || '$marked' != '[$cell]') {
                    failures.add('$view, side $side, $what: "$copied", marked $marked');
                  }
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'unified, a removed, an added and a changed row stay selected when a line comes above them, and copy as before',
          (tester) async {
            final failures = <String>[];
            final lines = <HunkLine>[
              _line('    1    1|above'),
              _line('-   2     |gone'),
              _line('    3    3|between'),
              _line('+        4|come'),
              _line('    5    5|between'),
              _line('~   6    6|a [-old -]{+new +}end'),
              _line('    7    7|below'),
            ];
            for (final _ClickView view in views.where((view) => view.layout == DiffLayoutSetting.unified)) {
              for (final (String shown, int times, String expected) in const [
                ('gone', 3, 'gone'),
                ('come', 3, 'come'),
                ('a old new end', 3, 'a old end\na new end'),
                ('a old new end', 2, 'end'),
              ]) {
                await show(tester, view, diffOf(lines));
                final Finder text = find.text(shown);
                await click(tester, tester.getRect(text).centerRight - const Offset(8, 0), times);
                expect(await copy(tester), expected, reason: '$view, $shown');
                await show(tester, view, diffOf(<HunkLine>[_line('-   1     |before'), ...lines]), anew: false);
                final String? copied = await copy(tester);
                if (copied != expected) {
                  failures.add('$view, $shown, $times clicks: "$copied"');
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'a line stays selected when a gap above it opens (every layout, each side)',
          (tester) async {
            final failures = <String>[];
            final diff = FileDiff(
              path: 'src/main.rs',
              kind: FileChangeKind.modified,
              fromPath: null,
              binary: false,
              modeChange: false,
              sections: const <HunkKey>[],
              hunks: <Hunk>[
                _hunk(<HunkLine>[_line('    1    1|first')], before: (start: 0, end: 1)),
                _hunk(<HunkLine>[_line('    5    5|last'), _line('    6    6|end')], before: (start: 4, end: 6)),
              ],
              removed: 0,
              added: 0,
              fingerprint: 'g',
              leftLineCount: 6,
            );
            for (final view in views) {
              final sides = view.layout == DiffLayoutSetting.sideBySide ? 2 : 1;
              for (var side = 0; side < sides; side++) {
                await show(
                  tester,
                  view,
                  diff,
                  readLines: (start, end) async => <HunkLine>[
                    for (var n = start + 1; n <= end; n++) _line('    $n    $n|opened $n'),
                  ],
                );
                await click(tester, tester.getCenter(find.text('last').at(side)), 3);
                await tester.tap(find.bySemanticsIdentifier('inspector-unchanged-show'));
                await tester.pumpAndSettle();
                expect(find.text('opened 4'), findsNWidgets(sides), reason: '$view');
                final String? copied = await copy(tester);
                if (copied != 'last') {
                  failures.add('$view, side $side: "$copied"');
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'a selection dragged over several lines, down or up, keeps both its edges at their characters when a line comes '
          'above, inside or below it, and takes in a line between them (every layout, each side)',
          (tester) async {
            final failures = <String>[];
            const texts = <String>['top', 'first words', 'middle', 'third words', 'tail'];
            for (final view in views) {
              for (var side = 0; side < (view.layout == DiffLayoutSetting.sideBySide ? 2 : 1); side++) {
                for (final up in const [false, true]) {
                  for (final (int at, String expected) in const [
                    (1, 'rst words\nmiddle\nthi'),
                    (2, 'rst words\ninserted\nmiddle\nthi'),
                    (3, 'rst words\nmiddle\ninserted\nthi'),
                    (4, 'rst words\nmiddle\nthi'),
                  ]) {
                    await show(tester, view, diffOf(inBoth(texts)));
                    final Offset first = beforeCharacter(tester, find.text('first words').at(side), 2);
                    final Offset third = beforeCharacter(tester, find.text('third words').at(side), 3);
                    await drag(tester, up ? third : first, up ? first : third);
                    expect(await copy(tester), 'rst words\nmiddle\nthi', reason: '$view, up: $up');
                    final changed = List<String>.of(texts)..insert(at, 'inserted');
                    await show(tester, view, diffOf(inBoth(changed)), anew: false);
                    final String? copied = await copy(tester);
                    // ⇧ + click moves the edge where the drag ended: the other one shows the direction.
                    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
                    await click(tester, beforeCharacter(tester, find.text('tail').at(side), 4), 1);
                    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
                    final String? extended = await copy(tester);
                    final from = up ? 'rd words\n' : 'rst words\n';
                    if (copied != expected ||
                        extended == null ||
                        !extended.startsWith(from) ||
                        !extended.endsWith('tail')) {
                      failures.add('$view, side $side, up: $up, at $at: "$copied", extended "$extended"');
                    }
                  }
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'once a line came above a selection dragged down or up, a ⇧-click on a line between its ends moves the end '
          'there and keeps the start (every layout, each side)',
          (tester) async {
            final failures = <String>[];
            const texts = <String>['first words', 'middle', 'third words'];
            for (final view in views) {
              for (var side = 0; side < (view.layout == DiffLayoutSetting.sideBySide ? 2 : 1); side++) {
                for (final up in const [false, true]) {
                  Offset at(String text, int offset) => beforeCharacter(tester, find.text(text).at(side), offset);
                  await show(tester, view, diffOf(inBoth(texts)));
                  await drag(
                    tester,
                    up ? at('third words', 3) : at('first words', 2),
                    up ? at('first words', 2) : at('third words', 3),
                  );
                  await show(tester, view, diffOf(inBoth(const ['new', ...texts])), anew: false);
                  await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
                  await click(tester, at('middle', 3), 1);
                  await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
                  final String? copied = await copy(tester);
                  if (copied != (up ? 'dle\nthi' : 'rst words\nmid')) {
                    failures.add('$view, side $side, up: $up: "$copied"');
                  }
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'side by side, a selection keeps its first and its last line when the sides pair anew, also where its drag '
          'started right of a short line or ended over the other cell (down and up, each side)',
          (tester) async {
            final failures = <String>[];
            FileDiff pairs({required List<String> old, required List<String> now}) => diffOf(<HunkLine>[
              for (final (int i, String text) in old.indexed) _line('-   ${i + 1}     |$text'),
              for (final (int i, String text) in now.indexed) _line('+        ${i + 1}|$text'),
            ]);
            const old = <String>['one', 'two', 'three', 'four'];
            const now = <String>['now one', 'now two', 'now three', 'now four'];
            for (final view in sideBySide) {
              for (final right in const [false, true]) {
                final (List<String> side, List<String> other) = right ? (now, old) : (old, now);
                Offset on(String text) => tester.getCenter(find.text(text));
                Offset rightOf(String text) => tester.getRect(find.text(text)).centerRight + const Offset(20, 0);
                for (final (String how, ValueGetter<Offset> from, ValueGetter<Offset> to)
                    in <(String, ValueGetter<Offset>, ValueGetter<Offset>)>[
                      ('down from right of the first', () => rightOf(side[0]), () => on(side[2])),
                      ('up to right of the first', () => on(side[2]), () => rightOf(side[0])),
                      ('down to the other cell', () => on(side[0]), () => on(other[2])),
                      ('up to the other cell', () => on(side[2]), () => on(other[0])),
                    ]) {
                  await show(tester, view, pairs(old: old, now: now));
                  await drag(tester, from(), to());
                  final String? before = await copy(tester);
                  expect(before, contains(side[1]), reason: '$view, right: $right, $how');
                  final more = <String>['new', ...side];
                  await show(tester, view, pairs(old: right ? old : more, now: right ? more : now), anew: false);
                  final String? copied = await copy(tester);
                  if (copied != before) {
                    failures.add('$view, right: $right, $how: "$copied" instead of "$before"');
                  }
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'the word or line selected by a click stays selected while only the marks of its changed words change '
          '(every layout)',
          (tester) async {
            final failures = <String>[];
            FileDiff pair(String left, String right) => diffOf(<HunkLine>[
              _line('    1    1|above'),
              _line('-   2     |$left'),
              _line('+        2|$right'),
              _line('~   3    3|low [-old-]{+new+} end'),
            ]);
            for (final view in views) {
              for (final (String name, FileDiff now, bool wordMarks) in <(String, FileDiff, bool)>[
                ('other words', pair('[-one-] two three', '{+zero+} two three'), true),
                ('no words', pair('one two three', 'new'), true),
                ('off', pair('one [-two-] three', 'one {+2+} three'), false),
              ]) {
                for (final text in <String>[
                  'one two three',
                  if (view.layout == DiffLayoutSetting.unified) 'low oldnew end',
                ]) {
                  for (final times in const [2, 3]) {
                    await show(tester, view, pair('one [-two-] three', 'one {+2+} three'));
                    await click(tester, beforeCharacter(tester, find.text(text), 5), times);
                    final String? before = await copy(tester);
                    expect(before, isNotNull, reason: '$view, $text, $times clicks');
                    await show(tester, view, now, wordMarks: wordMarks, anew: false);
                    final String? copied = await copy(tester);
                    if (copied != before) {
                      failures.add('$view, $name, $times clicks in "$text": "$copied" instead of "$before"');
                    }
                  }
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'a drag held while a line comes above goes on from the character it started at (every layout, each side)',
          (tester) async {
            final failures = <String>[];
            final lines = <HunkLine>[
              _line('    1    1|first words'),
              _line('    2    2|second words'),
              _line('    3    3|third words'),
              _line('    4    4|fourth words'),
            ];
            for (final view in views) {
              for (var side = 0; side < (view.layout == DiffLayoutSetting.sideBySide ? 2 : 1); side++) {
                for (final (String from, String by, String to, String expected) in const [
                  ('first words', 'second words', 'third words', 'rst words\nsecond words\nth'),
                  ('third words', 'second words', 'first words', 'rst words\nsecond words\nth'),
                ]) {
                  await show(tester, view, diffOf(lines));
                  final TestGesture mouse = await tester.startGesture(
                    beforeCharacter(tester, find.text(from).at(side), 2),
                    kind: PointerDeviceKind.mouse,
                  );
                  await tester.pump();
                  for (final at in const [5, 4, 3]) {
                    await mouse.moveTo(beforeCharacter(tester, find.text(by).at(side), at));
                    await tester.pump();
                  }
                  await show(tester, view, diffOf(<HunkLine>[_line('+        9|above'), ...lines]), anew: false);
                  for (final at in const [5, 3, 2]) {
                    await mouse.moveTo(beforeCharacter(tester, find.text(to).at(side), at));
                    await tester.pump();
                  }
                  await mouse.up();
                  await mouse.removePointer();
                  await tester.pump();
                  final String? copied = await copy(tester);
                  if (copied != expected) {
                    failures.add('$view, side $side, from $from: "$copied"');
                  }
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'a drag held while the line it started in goes selects nothing as the pointer moves on, and the clipboard '
          'keeps its text (every layout, each side)',
          (tester) async {
            final failures = <String>[];
            const rest = <String>['second words', 'third words', 'fourth words'];
            for (final view in views) {
              for (var side = 0; side < (view.layout == DiffLayoutSetting.sideBySide ? 2 : 1); side++) {
                await show(tester, view, diffOf(inBoth(const ['first words', ...rest])));
                Offset at(String text, int offset) => beforeCharacter(tester, find.text(text).at(side), offset);
                final TestGesture mouse = await tester.startGesture(
                  at('first words', 2),
                  kind: PointerDeviceKind.mouse,
                );
                await tester.pump();
                for (final offset in const [5, 4]) {
                  await mouse.moveTo(at('second words', offset));
                  await tester.pump();
                }
                expect(markedIn(tester, find.byType(Text)), isNotEmpty, reason: '$view, side $side');
                await show(tester, view, diffOf(inBoth(const ['other', ...rest])), anew: false);
                for (final offset in const [5, 3]) {
                  await mouse.moveTo(at('third words', offset));
                  await tester.pump();
                }
                await mouse.up();
                await mouse.removePointer();
                await tester.pump();
                final String? copied = await copy(tester);
                final List<int> marked = markedIn(tester, find.byType(Text));
                if (copied != null || marked.isNotEmpty) {
                  failures.add('$view, side $side: "$copied", marked $marked');
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'the open right-click menu stays, and its Copy copies the same line (every layout)',
          (tester) async {
            final failures = <String>[];
            final lines = <HunkLine>[_line('    1    1|above'), _line('    2    2|short'), _line('    3    3|below')];
            final copies = <String>[];
            answerClipboard(tester, copies.add);
            for (final view in views) {
              copies.clear();
              await show(tester, view, diffOf(lines), inUndoTimeline: true);
              final Offset at = tester.getCenter(find.text('short').first);
              await click(tester, at, 3);
              await rightClick(tester, at);
              expect(find.text('Copy'), findsOneWidget, reason: '$view');
              await show(
                tester,
                view,
                diffOf(<HunkLine>[_line('    9    9|new'), ...lines]),
                anew: false,
                inUndoTimeline: true,
              );
              await tester.pumpAndSettle();
              final bool open = find.text('Copy').evaluate().isNotEmpty;
              if (open) {
                await tester.tap(find.text('Copy'));
                await tester.pumpAndSettle();
              }
              if (copies.singleOrNull != 'short') {
                failures.add('$view, open: $open: $copies');
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'the open right-click menu closes when the selected line is gone (every layout)',
          (tester) async {
            final failures = <String>[];
            for (final view in views) {
              await show(tester, view, diffOf(inBoth(const ['above', 'short', 'below'])), inUndoTimeline: true);
              final Offset at = tester.getCenter(find.text('short').first);
              await click(tester, at, 3);
              await rightClick(tester, at);
              expect(find.text('Copy'), findsOneWidget, reason: '$view');
              await show(
                tester,
                view,
                diffOf(inBoth(const ['above', 'other', 'below'])),
                anew: false,
                inUndoTimeline: true,
              );
              await tester.pumpAndSettle();
              if (find.text('Copy').evaluate().isNotEmpty) {
                failures.add('$view');
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'nothing is selected once the line of a selected edge is gone or the two edges\' lines changed places, and the '
          'clipboard keeps its text (every layout, each side)',
          (tester) async {
            final failures = <String>[];
            const gone = <String>['above', 'other', 'middle', 'stays', 'below'];
            const swapped = <String>['above', 'stays', 'middle', 'gone', 'below'];
            for (final view in views) {
              for (var side = 0; side < (view.layout == DiffLayoutSetting.sideBySide ? 2 : 1); side++) {
                for (final (String from, String to, List<String> now) in const [
                  ('gone', 'gone', gone),
                  ('gone', 'stays', gone),
                  ('stays', 'gone', gone),
                  ('gone', 'stays', swapped),
                ]) {
                  await show(tester, view, diffOf(inBoth(const ['above', 'gone', 'middle', 'stays', 'below'])));
                  final Finder press = find.text(from).at(side);
                  if (from == to) {
                    await click(tester, tester.getCenter(press), 3);
                  } else {
                    await drag(
                      tester,
                      beforeCharacter(tester, press, 2),
                      beforeCharacter(tester, find.text(to).at(side), 2),
                    );
                  }
                  expect(await copy(tester), isNotNull, reason: '$view, $from to $to');
                  await show(tester, view, diffOf(inBoth(now)), anew: false);
                  final String? copied = await copy(tester);
                  final List<int> marked = markedIn(tester, find.byType(Text));
                  if (copied != null || marked.isNotEmpty) {
                    failures.add('$view, side $side, $from to $to, now $now: "$copied", marked $marked');
                  }
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );
      });

      group('with a line selected by a triple click,', () {
        // Wider than the Undo Timeline's 800 px.
        final FileDiff tall = diffOf(<HunkLine>[
          _line('    1    1|short'),
          for (var n = 2; n <= 40; n++) _line(' ${'$n'.padLeft(4)} ${'$n'.padLeft(4)}|line $n ${'.' * 200}'),
        ]);

        testWidgets(
          'a drag of a scroll bar scrolls and keeps the selection, with the mouse and by touch (every layout, each bar)',
          (tester) async {
            final failures = <String>[];
            for (final view in views) {
              for (final PointerDeviceKind kind in const [PointerDeviceKind.mouse, PointerDeviceKind.touch]) {
                for (final bar in <String>['bottom', if (!view.together) 'bottom right', 'vertical']) {
                  await show(tester, view, tall);
                  await click(tester, tester.getCenter(find.text('short').first), 3);
                  final ZsScrollArea area = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea));
                  final Rect rect = tester.getRect(find.byType(ZsScrollArea));
                  final double inGutter = 7 * view.zoom;
                  final (ScrollController controller, Offset from, Offset by) = switch (bar) {
                    'bottom' => (
                      area.horizontalController!,
                      rect.bottomLeft + Offset(20, -inGutter),
                      const Offset(30, 0),
                    ),
                    'bottom right' => (
                      area.trailingHorizontalController!,
                      rect.bottomCenter + Offset(20, -inGutter),
                      const Offset(30, 0),
                    ),
                    _ => (area.controller!, rect.topRight + Offset(-inGutter, 20), const Offset(0, 30)),
                  };
                  final TestGesture pointer = await tester.startGesture(from, kind: kind);
                  // Past the press timeout, as when the pointer rests on the bar first.
                  await tester.pump(const Duration(milliseconds: 150));
                  await pointer.moveBy(by);
                  await tester.pump();
                  await pointer.moveBy(by);
                  await tester.pump();
                  await pointer.up();
                  await pointer.removePointer();
                  await tester.pump();
                  final String? copied = await copy(tester);
                  if (controller.offset <= 0 || copied != 'short') {
                    failures.add('$view, $kind, $bar: scrolled by ${controller.offset}, "$copied"');
                  }
                  await tester.pumpAndSettle();
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'a click on a bar\'s track and a right-click on a bar keep the selection, and no menu opens (every layout)',
          (tester) async {
            final failures = <String>[];
            for (final view in views) {
              for (final inUndoTimeline in const [false, true]) {
                for (final secondary in const [false, true]) {
                  await show(tester, view, tall, inUndoTimeline: inUndoTimeline);
                  await click(tester, tester.getCenter(find.text('short').first), 3);
                  final ZsScrollArea area = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea));
                  if (inUndoTimeline) {
                    // The bottom bar lies below the view's 40 lines.
                    final ScrollPosition timeline = Scrollable.of(
                      tester.element(find.byType(InspectorDiffView)),
                    ).position;
                    timeline.jumpTo(timeline.maxScrollExtent);
                    await tester.pump();
                  }
                  final Rect rect = tester.getRect(find.byType(ZsScrollArea));
                  final at = Offset(rect.center.dx - 10, rect.bottom - 7 * view.zoom);
                  if (secondary) {
                    await rightClick(tester, at);
                  } else {
                    await click(tester, at, 1);
                  }
                  final bool menu = find.text('Select All').evaluate().isNotEmpty;
                  final double offset = area.horizontalController!.offset;
                  final String? copied = await copy(tester);
                  if (copied != 'short' || menu || (offset > 0) == secondary) {
                    failures.add(
                      '$view, undo timeline: $inUndoTimeline, right: $secondary: "$copied", menu: $menu, at $offset',
                    );
                  }
                  await tester.pumpAndSettle();
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );

        testWidgets(
          'a press on a bar, with either button, closes the open right-click menu (every layout)',
          (tester) async {
            final failures = <String>[];
            // Low enough that the bottom bar shows below them.
            final FileDiff low = diffOf(tall.hunks.single.lines.take(5).toList());
            for (final view in views) {
              for (final secondary in const [false, true]) {
                await show(tester, view, low, inUndoTimeline: true);
                final Offset line = tester.getCenter(find.text('short').first);
                await click(tester, line, 3);
                await rightClick(tester, line);
                expect(find.text('Copy'), findsOneWidget, reason: '$view');
                final ZsScrollArea area = tester.widget<ZsScrollArea>(find.byType(ZsScrollArea));
                final Rect rect = tester.getRect(find.byType(ZsScrollArea));
                final bar = Offset(rect.center.dx - 10, rect.bottom - 7 * view.zoom);
                expect(tester.getRect(find.byType(MaterialApp)).contains(bar), isTrue, reason: '$view');
                if (secondary) {
                  await rightClick(tester, bar);
                } else {
                  await click(tester, bar, 1);
                  await tester.pumpAndSettle();
                  expect(area.horizontalController!.offset, greaterThan(0), reason: '$view: the press is on the bar');
                }
                final bool open = find.text('Copy').evaluate().isNotEmpty;
                final String? copied = await copy(tester);
                if (open || copied != 'short') {
                  failures.add('$view, right: $secondary: open: $open, "$copied"');
                }
              }
            }
            expectNone(failures);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );
      });

      testWidgets(
        'where the content fits, a triple click on the gutter of the vertical bar selects the line there (every layout)',
        (tester) async {
          final failures = <String>[];
          for (final view in views) {
            await show(tester, view, diffOf(<HunkLine>[_line('    1    1|short'), _line('    2    2|other')]));
            final Rect area = tester.getRect(find.byType(ZsScrollArea));
            final double middle = tester.getCenter(find.text('short').first).dy;
            final String? copied = await copyAfter(tester, Offset(area.right - 3, middle), 3);
            if (copied != 'short') {
              failures.add('$view: "$copied"');
            }
          }
          expectNone(failures);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );
    });
  });
}

// Ralph's jj example (commit 671e4eaca, lib/src/git.rs) as the pinned CLI prints it (`hunks.rs`' witness).
const _jj = <String>[
  ' 2453 2453|        .into_inner()',
  '~2454 2454|        .map_err(|err| {+{\n+}',
  '+     2455|{+            let (source, out) = err.into_parts();+}',
  '+     2456|{+            let path = out.get_ref().lock_path().to_owned();+}',
  '+     2457|{+            PathError { path, source }+}',
  '+     2458|{+        })+}',
  '~2454 2459|{+        .map_err(+}GitResetHeadError::from_git[-(err.into_error())-])?;',
  ' 2455 2460|    lock.commit()',
];

// The stepper.dart edits (10.32's demo data) and Ralph's widget-test block over the inline limit.
const _stepper = <String>[
  '~  12   12|    child: Text(isLastStep ? [-s.functionWizard_save-]{+saveLabel+} : s.functionWizard_next),',
  '~  42   44|  {+// Small side padding.+}',
  '~  42   45|{+  +}padding: Spacing.[-spacing8-]{+spacing2+},',
];
const _block = <String>[
  '-   9     |  [-// The-] phone [-layout-] on a [-device.-]',
  '-  10     |[-  testWidgets(\'shows Funktion speichern-]\', (tester) async {',
  '+        8|  // {+The+} {+tablet shows the long label.+}',
  '+        9|{+    await fillGeneralStep(tester);+}',
];

/// A line in `hunks.rs`' test notation of the color-words lines: a kind (` ` context, `-` removed, `+` added, `~`
/// changed, `#` conflict header), the left and the right number right-aligned in four columns (blank for none), `|`,
/// then the text with `[-…-]` around a removed run and `{+…+}` around an added one. The line's `\n` is an equal run
/// (it joins a last equal run) unless the text spells its `\n` out; [newline] false leaves it out.
HunkLine _line(String spec, {bool newline = true}) {
  final HunkLineKind kind = switch (spec[0]) {
    '-' => HunkLineKind.removed,
    '+' => HunkLineKind.added,
    '~' => HunkLineKind.changed,
    '#' => HunkLineKind.conflictHeader,
    _ => HunkLineKind.context,
  };
  final String body = spec.substring(spec.indexOf('|') + 1);
  final List<Segment> segments = _segmentsOf(body);
  if (newline && !body.contains('\n')) {
    segments.isEmpty || segments.last.kind != SegmentKind.equal
        ? segments.add(const Segment(kind: SegmentKind.equal, text: '\n'))
        : segments.last = Segment(kind: SegmentKind.equal, text: '${segments.last.text}\n');
  }
  return HunkLine(
    kind: kind,
    text: segments.map((s) => s.text).join(),
    segments: segments,
    left: kind == HunkLineKind.conflictHeader ? null : _lineNumber(spec.substring(1, 5)),
    right: kind == HunkLineKind.conflictHeader ? null : _lineNumber(spec.substring(6, 10)),
  );
}

/// The line number in [digits], or null when they are blank.
int? _lineNumber(String digits) => digits.trim().isEmpty ? null : int.parse(digits.trim());

/// The segments of a [_line]'s text [body], adjacent runs of one kind joined.
List<Segment> _segmentsOf(String body) {
  final segments = <Segment>[];
  for (final RegExpMatch match in RegExp(r'\[-([\s\S]*?)-\]|\{\+([\s\S]*?)\+\}|([^\[{]+|[\[{])').allMatches(body)) {
    final (SegmentKind segmentKind, String text) = match[1] != null
        ? (SegmentKind.removed, match[1]!)
        : match[2] != null
        ? (SegmentKind.added, match[2]!)
        : (SegmentKind.equal, match[3]!);
    if (segments.isNotEmpty && segments.last.kind == segmentKind) {
      segments.last = Segment(kind: segmentKind, text: segments.last.text + text);
    } else {
      segments.add(Segment(kind: segmentKind, text: text));
    }
  }
  return segments;
}

Hunk _hunk(List<HunkLine> lines, {({int start, int end}) before = (start: 4, end: 7), String? symbol}) => Hunk(
  before: before,
  after: (start: 4, end: 6),
  symbol: symbol,
  sections: const [],
  removed: lines.where((l) => l.kind == HunkLineKind.removed).length,
  added: lines.where((l) => l.kind == HunkLineKind.added).length,
  lines: lines,
);

// Ralph's `text_field.dart` (Story 10.41): a `TextField` wrapped in `Semantics(`, as the pinned CLI prints it — old
// lines 6-32 without their six spaces of indentation.
const _textFieldFields = <String>[
  'controller: controller,',
  'enabled: enabled,',
  'style: textStyle,',
  'keyboardType: keyboardType,',
  'textInputAction: textInputAction,',
  'textCapitalization: textCapitalization,',
  'autocorrect: autocorrect,',
  'enableSuggestions: enableSuggestions,',
  'focusNode: focusNode,',
  'obscureText: obscureText,',
  'decoration: InputDecoration(',
  '  label: label,',
  '  hintText: hintText,',
  '  helperText: helperText,',
  '  error: error,',
  '  prefixIcon: prefixIcon != null ? Opacity(opacity: opacity, child: prefixIcon) : null,',
  '  suffixIcon: _buildTrailing(),',
  '  counterText: counterText,',
  '  alignLabelWithHint: alignLabelWithHint,',
  '),',
  'onChanged: onChanged,',
  'onSubmitted: onSubmitted,',
  'autofocus: autofocus,',
  'maxLength: maxLength,',
  'minLines: minLines,',
  'maxLines: maxLines,',
  'buildCounter: buildCounter,',
];

FileDiff _file({
  List<Hunk> hunks = const <Hunk>[],
  bool binary = false,
  bool modeChange = false,
  String fingerprint = 'f',
}) => FileDiff(
  path: 'src/main.rs',
  kind: FileChangeKind.modified,
  fromPath: null,
  binary: binary,
  modeChange: modeChange,
  sections: const [],
  hunks: hunks,
  removed: 0,
  added: 0,
  fingerprint: fingerprint,
);

String _num(int? number) => '${number ?? ''}'.padLeft(4);

const _textFieldSections = <HunkKey>[
  HunkKey(oldStart: 4, oldCount: 20, newStart: 4, newCount: 30),
  HunkKey(oldStart: 25, oldCount: 7, newStart: 35, newCount: 0),
];

/// Field [i] moved right by two spaces: old 6 + [i] against new 8 + [i], the added spaces marked as jj marks them.
HunkLine _textFieldMoved(String kind, int i) {
  final String field = _textFieldFields[i];
  final String rest = field.trimLeft();
  return _line('$kind${_num(6 + i)} ${_num(8 + i)}|${' ' * (6 + field.length - rest.length)}{+  +}$rest');
}

List<HunkLine> _textFieldHead() => <HunkLine>[
  _line('    1    1|  Widget build(BuildContext context) {'),
  _line('    2    2|    final prefixIcon = this.prefixIcon;'),
  _line('    3    3|    final opacity = enabled ? 1.0 : 0.38;'),
  _line('    4    4|'),
  _line('~   5    5|    return {+Semantics(+}'),
  _line('+        6|{+      identifier: identifier,+}'),
  _line('~   5    7|{+      child: +}TextField('),
];

List<HunkLine> _textFieldTail() => <HunkLine>[
  _line('   33   36|    );'),
  _line('   34   37|  }'),
  _line('   35   38|}'),
];

/// The exact read: one hunk of two parts.
FileDiff _textFieldFile({String fingerprint = 'f'}) => FileDiff(
  path: 'src/main.rs',
  kind: FileChangeKind.modified,
  fromPath: null,
  binary: false,
  modeChange: false,
  sections: _textFieldSections,
  hunks: <Hunk>[
    Hunk(
      before: (start: 0, end: 35),
      after: (start: 0, end: 38),
      symbol: null,
      sections: _textFieldSections,
      removed: 27,
      added: 30,
      lines: <HunkLine>[
        ..._textFieldHead(),
        for (var i = 0; i < 19; i++) _textFieldMoved('~', i),
        for (var i = 19; i < 27; i++) _line('+     ${_num(8 + i)}|{+        ${_textFieldFields[i]}+}'),
        _line('   25   35|      ),'),
        for (var i = 20; i < 27; i++) _line('-${_num(6 + i)}     |[-      ${_textFieldFields[i]}-]'),
        ..._textFieldTail(),
      ],
    ),
  ],
  removed: 27,
  added: 30,
  fingerprint: fingerprint,
);

/// The read at `-w`: its two hunks and the 27 lines that changed only in whitespace.
FileDiff _textFieldIgnoring() => FileDiff(
  path: 'src/main.rs',
  kind: FileChangeKind.modified,
  fromPath: null,
  binary: false,
  modeChange: false,
  sections: _textFieldSections,
  hunks: <Hunk>[
    Hunk(
      before: (start: 0, end: 8),
      after: (start: 0, end: 10),
      symbol: null,
      sections: const <HunkKey>[],
      removed: 1,
      added: 3,
      lines: <HunkLine>[..._textFieldHead(), for (var i = 0; i < 3; i++) _textFieldMoved(' ', i)],
    ),
    Hunk(
      before: (start: 29, end: 35),
      after: (start: 31, end: 38),
      symbol: null,
      sections: const <HunkKey>[],
      removed: 0,
      added: 1,
      lines: <HunkLine>[
        for (var i = 24; i < 27; i++) _textFieldMoved(' ', i),
        _line('+       35|{+      ),+}'),
        ..._textFieldTail(),
      ],
    ),
  ],
  removed: 1,
  added: 4,
  fingerprint: 'w',
  whitespaceLines: <HunkLine>[for (var i = 0; i < 27; i++) _textFieldMoved(' ', i)],
);

// Ralph's `parse_test.go` hunk from the change `qrxplumm` (design `whitespace-picks-data.js`): the rows'
// kinds and numbers as jj prints them, the text replaced by `o<old>` / `n<new>` (`c<old>` for context, `w<old>` for a
// pair that changed only in whitespace) so each row is found by its text. Exact sections A (old 144–170 / new 144–146),
// B (old 174–189 / new 150–151) and C (old 194 / new 156); under `-w` new 147–149 pair with old 156–158 and new
// 151–152 with old 163–164, so old 171–173 and 190, context in the exact read, show as removed.
const _parseA = HunkKey(oldStart: 143, oldCount: 27, newStart: 143, newCount: 3);
const _parseB = HunkKey(oldStart: 173, oldCount: 16, newStart: 149, newCount: 2);
const _parseC = HunkKey(oldStart: 193, oldCount: 1, newStart: 155, newCount: 1);
const _parseSections = <HunkKey>[_parseA, _parseB, _parseC];

String _parseCtx(int left, int right) => ' ${_num(left)} ${_num(right)}|c$left';
String _parseRem(int left) => '-${_num(left)}     |[-o$left-]';
String _parseAdd(int right) => '+     ${_num(right)}|{+n$right+}';
String _parseChg(int left, int right) => '~${_num(left)} ${_num(right)}|[-o$left-]{+n$right+}';
String _parseWs(int left, int right) => ' ${_num(left)} ${_num(right)}|{+  +}w$left';

const _parseWsPairs = <(int, int)>[(156, 147), (157, 148), (158, 149), (163, 151), (164, 152)];

/// The exact read: one hunk, old 141–197 / new 141–159, of sections A, B and C.
FileDiff _parseTestFile() => FileDiff(
  path: 'src/main.rs',
  kind: FileChangeKind.modified,
  fromPath: null,
  binary: false,
  modeChange: false,
  sections: _parseSections,
  hunks: <Hunk>[
    Hunk(
      before: (start: 140, end: 197),
      after: (start: 140, end: 159),
      symbol: null,
      sections: _parseSections,
      removed: 44,
      added: 6,
      lines: <HunkLine>[
        for (var n = 141; n <= 143; n++) _line(_parseCtx(n, n)),
        for (var n = 144; n <= 170; n++) _line(_parseRem(n)),
        for (var n = 144; n <= 146; n++) _line(_parseAdd(n)),
        for (var n = 171; n <= 173; n++) _line(_parseCtx(n, n - 24)),
        for (var n = 174; n <= 189; n++) _line(_parseRem(n)),
        for (var n = 150; n <= 151; n++) _line(_parseAdd(n)),
        for (var n = 190; n <= 193; n++) _line(_parseCtx(n, n - 38)),
        _line(_parseChg(194, 156)),
        for (var n = 195; n <= 197; n++) _line(_parseCtx(n, n - 38)),
      ],
    ),
  ],
  removed: 44,
  added: 6,
  fingerprint: 'f',
);

/// The read at `-w`, as `jj diff -w --color-words` prints it, and its pairs that changed only in whitespace.
FileDiff _parseTestIgnoring() => FileDiff(
  path: 'src/main.rs',
  kind: FileChangeKind.modified,
  fromPath: null,
  binary: false,
  modeChange: false,
  sections: _parseSections,
  hunks: <Hunk>[
    Hunk(
      before: (start: 140, end: 197),
      after: (start: 140, end: 159),
      symbol: null,
      sections: const <HunkKey>[],
      removed: 0,
      added: 0,
      lines: <HunkLine>[
        for (var n = 141; n <= 143; n++) _line(_parseCtx(n, n)),
        _line(_parseAdd(144)),
        _line(_parseChg(144, 145)),
        _line(_parseChg(145, 146)),
        for (var n = 146; n <= 152; n++) _line(_parseRem(n)),
        _line(_parseChg(153, 146)),
        _line(_parseRem(154)),
        _line(_parseChg(155, 146)),
        for (final (int left, int right) in _parseWsPairs.take(3)) _line(_parseWs(left, right)),
        _line(_parseChg(159, 150)),
        _line(_parseRem(160)),
        _line(_parseRem(161)),
        _line(_parseChg(162, 150)),
        for (final (int left, int right) in _parseWsPairs.skip(3)) _line(_parseWs(left, right)),
        for (var n = 165; n <= 190; n++) _line(_parseRem(n)),
        for (var n = 191; n <= 193; n++) _line(_parseCtx(n, n - 38)),
        _line(_parseChg(194, 156)),
        for (var n = 195; n <= 197; n++) _line(_parseCtx(n, n - 38)),
      ],
    ),
  ],
  removed: 0,
  added: 0,
  fingerprint: 'w',
  whitespaceLines: <HunkLine>[for (final (int left, int right) in _parseWsPairs) _line(_parseWs(left, right))],
);

// `a c o… pp` → `A c m… "  pp" o…`, as the real-worker split test in graph_actions_test.dart reads it. Exact: a→A
// (S0), the m line and `  pp` added (S1) above the context o line, pp removed (S2) below it. At `-w` the pair pp/`  pp`
// ties S1 and S2, and the o line reads as moved: removed right above the m line (S1's), added below the pair.
const _tiedS0 = HunkKey(oldStart: 0, oldCount: 1, newStart: 0, newCount: 1);
const _tiedS1 = HunkKey(oldStart: 2, oldCount: 0, newStart: 2, newCount: 2);
const _tiedS2 = HunkKey(oldStart: 3, oldCount: 1, newStart: 5, newCount: 0);
const _tiedSections = <HunkKey>[_tiedS0, _tiedS1, _tiedS2];

/// A file of the tied fixture whose one hunk holds [specs] and [hunkSections].
FileDiff _tiedFile(List<String> specs, List<HunkKey> hunkSections, {List<String> spaces = const <String>[]}) =>
    FileDiff(
      path: 'src/main.rs',
      kind: FileChangeKind.modified,
      fromPath: null,
      binary: false,
      modeChange: false,
      sections: _tiedSections,
      hunks: <Hunk>[
        Hunk(
          before: (start: 0, end: 4),
          after: (start: 0, end: 5),
          symbol: null,
          sections: hunkSections,
          removed: 2,
          added: 3,
          lines: <HunkLine>[for (final String spec in specs) _line(spec)],
        ),
      ],
      removed: 2,
      added: 3,
      fingerprint: spaces.isEmpty ? 'f' : 'w',
      whitespaceLines: <HunkLine>[for (final String spec in spaces) _line(spec)],
    );

/// The exact read of the tied fixture.
FileDiff _tiedExact() => _tiedFile(const <String>[
  '~   1    1|[-a-]{+A+}',
  '    2    2|c',
  '+        3|{+m1 m2 m3 m4+}',
  '+        4|{+  pp+}',
  '    3    5|o1 o2 o3 o4',
  '-   4     |[-pp-]',
], _tiedSections);

/// The read at `-w` of the tied fixture.
FileDiff _tiedIgnoring() => _tiedFile(
  const <String>[
    '~   1    1|[-a-]{+A+}',
    '    2    2|c',
    '-   3     |[-o1-] [-o2-] [-o3-] [-o4-]',
    '+        3|{+m1+} {+m2+} {+m3+} {+m4+}',
    '    4    4|{+  +}pp',
    '+        5|{+o1 o2 o3 o4+}',
  ],
  const <HunkKey>[_tiedS0, _tiedS1],
  spaces: const <String>['    4    4|{+  +}pp'],
);

/// The row showing [text]: unified the row's stack, side by side the row.
Finder _rowOf(String text, DiffLayoutSetting layout) => find
    .ancestor(
      of: find.text(text),
      matching: find.byType(layout == DiffLayoutSetting.unified ? Stack : IntrinsicHeight),
    )
    .first;

/// The pick column of the grip strip on [row] (Hunk Grip Study), and its grip column's fill; null for a row of no part.
({Color pick, Color grip})? _stripOf(WidgetTester tester, Finder row) {
  final Finder pick = find.descendant(of: row, matching: find.byKey(const ValueKey<String>('inspector-grip-pick')));
  if (pick.evaluate().isEmpty) {
    return null;
  }
  final Finder grip = find.descendant(of: row, matching: find.byKey(const ValueKey<String>('inspector-grip-handle')));
  return (
    pick: tester.widget<ColoredBox>(pick.first).color,
    grip: (tester.widget<DecoratedBox>(grip.first).decoration as BoxDecoration).color!,
  );
}

/// Whether [text]'s row shows its strip's pick column: picked, or the pointer on the part.
bool _lit(WidgetTester tester, String text, [DiffLayoutSetting layout = DiffLayoutSetting.unified]) =>
    (_stripOf(tester, _rowOf(text, layout))?.pick.a ?? 0) > 0;

/// How a [_ZoomedDiff] stands: its layout, whether the sides scroll together, with the part gutter or not, its zoom.
typedef _ClickView = ({DiffLayoutSetting layout, bool together, bool gutter, double zoom});

/// [diff] in a view [width] wide (420), 300 high when [bounded] (else in a vertical scroll, as the operation view), in a window
/// zoomed by [zoom] (Story 10.52).
class _ZoomedDiff extends StatelessWidget {
  const _ZoomedDiff({
    required this.diff,
    required this.layout,
    this.zoom = 1,
    this.bounded = true,
    this.wordMarks = true,
    this.ignoring,
    this.scrollTogether = true,
    this.partPicked,
    this.lineMenu,
    this.readLines,
    this.width = 420,
  });

  final FileDiff diff;
  final DiffLayoutSetting layout;
  final double zoom;
  final double width;
  final bool bounded;
  final bool wordMarks;
  final bool scrollTogether;

  /// The parts' picks; with them the rows lead with the part gutter.
  final HunkPartPicked? partPicked;

  /// The lines' right-click menu, in place of the selection's own.
  final DiffLineMenu? lineMenu;

  /// What a gap row opens; null: it shows its count only.
  final HunkLinesRead? readLines;

  /// The read at `-w`, shown with whitespace ignored; null shows the exact lines.
  final FileDiff? ignoring;

  @override
  Widget build(BuildContext context) {
    final Widget view = SizedBox(
      width: width,
      height: bounded ? 300 : null,
      child: InspectorDiffView(
        path: 'src/main.rs',
        diff: diff,
        error: null,
        layout: layout,
        onLayoutChanged: (_) {},
        wordMarks: wordMarks,
        whitespace: ignoring == null ? DiffWhitespaceSetting.showAll : DiffWhitespaceSetting.ignoreAll,
        ignoring: ignoring,
        scrollTogether: scrollTogether,
        partPicked: partPicked,
        onPartToggled: partPicked == null ? null : (_) {},
        lineMenu: lineMenu,
        readLines: readLines,
      ),
    );
    // A window's app adds the text shortcuts (⌘C); the shell host alone has none.
    return WindowZoomBox(
      scale: zoom,
      child: shellHost(
        DefaultTextEditingShortcuts(
          child: bounded ? Align(alignment: Alignment.topLeft, child: view) : SingleChildScrollView(child: view),
        ),
      ),
    );
  }
}
