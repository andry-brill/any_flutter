import 'package:any_text/any_text.dart' as text;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  testWidgets('resizing, replacing and removing measured candidates releases owned layouts', (tester) async {
    for (var i = 0; i < 16; i++) {
      await pumpText(
        tester,
        text.Text(
          text.TextContent.stretched(const text.TextContent.plain('Archive'), text.TextContent.plain('Entry $i')),
          locale: Locale(i.isOdd ? 'fr' : 'en'),
          compacts: [if (i % 3 != 0) text.TextContent.plain('Entry $i', ellipsis: text.TextEllipsis.start)],
        ),
        width: i.isOdd ? 65 : 300,
        scale: 1 + i / 30,
      );
      final box = tester.renderObject<RenderBox>(find.byType(text.Text));
      expect(box.getDryLayout(box.constraints), box.size);
      expect(box.getMaxIntrinsicHeight(20), greaterThan(0));
      expect(box.getMinIntrinsicWidth(double.infinity), greaterThanOrEqualTo(0));
      if (i % 4 == 0) await tester.pumpWidget(const SizedBox());
    }
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
