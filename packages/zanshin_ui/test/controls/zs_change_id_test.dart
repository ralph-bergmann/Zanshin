// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanshin_ui/src/controls/zs_change_id.dart';
import 'package:zanshin_ui/src/design/zs_colors.dart';
import 'package:zanshin_ui/src/design/zs_type.dart';

import '../helpers/bold_marks.dart';
import '../helpers/zs_host.dart';

const _id = 'xsytzwlpqrstuvwxyzklmnopqrstuvwx';

void main() {
  test('the unique prefix and /n are bold, the rest is not', () {
    expect(_marks(const ZsChangeId(_id, prefix: 2, offset: 1)), '*xs*ytzwlp*/1*');
    expect(_marks(const ZsChangeId(_id, prefix: 2, offset: 0)), '*xs*ytzwlp*/0*', reason: '0 is an offset');
    expect(_marks(const ZsChangeId(_id, prefix: 2)), '*xs*ytzwlp');
  });

  test('an unknown prefix makes nothing bold, /n included', () {
    expect(_marks(const ZsChangeId(_id)), 'xsytzwlp');
    expect(_marks(const ZsChangeId(_id, offset: 1)), 'xsytzwlp/1');
  });

  test('max(prefix, length) characters show, and an id shorter than that shows whole', () {
    expect(_marks(const ZsChangeId(_id, prefix: 2, offset: 1), length: ZsChangeId.cardLength), '*xs*ytz*/1*');
    expect(_marks(const ZsChangeId(_id, prefix: 10, offset: 1)), '*xsytzwlpqr**/1*');
    expect(_marks(const ZsChangeId('xsy', prefix: 2)), '*xs*y');
    expect(_marks(const ZsChangeId('xsy', prefix: 9)), '*xsy*');
  });

  test('the plain text is what the span paints, and the copied text is the whole id with /n', () {
    const divergent = ZsChangeId(_id, prefix: 2, offset: 1);
    expect(divergent.short(), divergent.span(ZsType.id, strong: ZsColors.night.text).toPlainText());
    expect(divergent.short(ZsChangeId.cardLength), 'xsytz/1');
    expect(divergent.full, '$_id/1');
    expect(const ZsChangeId(_id, prefix: 2).full, _id);
  });

  test('a sentence that names the id shows it with its bold parts; another sentence stays', () {
    const id = ZsChangeId(_id, prefix: 2, offset: 1);
    String marks(String sentence) => boldMarks(id.within(sentence, ZsType.id, strong: ZsColors.night.text));
    expect(marks('A tag is named xsytzwlp/1 too, on xsytzwlp/1.'), 'A tag is named xsytzwlp/1 too, on *xs*ytzwlp*/1*.');
    expect(marks('Nothing here.'), 'Nothing here.');
  });

  test('ids are equal by value', () {
    final int prefix = int.parse('2');
    expect(const ZsChangeId(_id, prefix: 2, offset: 1), ZsChangeId(_id, prefix: prefix, offset: 1));
    expect(const ZsChangeId(_id, prefix: 2, offset: 1), isNot(const ZsChangeId(_id, prefix: 2)));
  });

  testWidgets('the widget paints one line in the style given and reads out what it paints', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(zsHost(const ZsChangeIdText(ZsChangeId(_id, prefix: 2, offset: 1))));
    final RichText text = tester.widget(find.byType(RichText));
    expect(boldMarks(text.text), '*xs*ytzwlp*/1*');
    final colors = <String, Color?>{};
    text.text.visitChildren((span) {
      if (span case TextSpan(:final String text)) {
        colors[text] = span.style?.color;
      }
      return true;
    });
    expect(colors['xs'], ZsColors.night.text);
    expect(colors['/1'], ZsColors.night.text);
    expect(find.bySemanticsLabel('xsytzwlp/1'), findsOneWidget);
    semantics.dispose();
  });
}

String _marks(ZsChangeId id, {int length = ZsChangeId.length}) =>
    boldMarks(id.span(ZsType.id, strong: ZsColors.night.text, length: length));
