// SPDX-License-Identifier: MIT

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The drawn texts of each row in the notifications list or callout, top to bottom, without the rows' footers; [of] is
/// the part of the window to look in. A row without names is one text, as long as it draws no diagram.
List<List<Text>> notificationTexts(WidgetTester tester, {Finder? of}) {
  final Finder rows = find.byKey(const ValueKey<String>('notification-text'));
  return <List<Text>>[
    for (final Element row in (of == null ? rows : find.descendant(of: of, matching: rows)).evaluate())
      tester
          .widgetList<Text>(
            find.descendant(
              of: find.byElementPredicate((element) => identical(element, row)),
              matching: find.byType(Text),
              matchRoot: true,
            ),
          )
          .toList(),
  ];
}

/// What [texts] show, each on lines of its own.
String drawnText(List<Text> texts) => texts.map((text) => text.data ?? text.textSpan!.toPlainText()).join('\n');
