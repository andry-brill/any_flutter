import 'package:any_text/any_text.dart' as text;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  testWidgets('nested runs retain the complete spoken label at every width', (tester) async {
    const span = TextSpan(
      text: 'Caf',
      children: [
        TextSpan(
          text: 'e',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        TextSpan(
          text: '\u0301',
          children: [
            TextSpan(text: '👩🏽‍💻', semanticsLabel: ' coder '),
            TextSpan(text: 'Résumé'),
          ],
        ),
      ],
    );
    for (final direction in TextDirection.values) {
      for (final placement in [text.TextEllipsis.start, text.TextEllipsis.middle]) {
        for (final width in [300.0, 95.0, 42.0, 1.0]) {
          await pumpText(
            tester,
            text.Text(text.TextContent.rich(span), ellipsis: placement),
            width: width,
            direction: direction,
          );
          expect(find.semantics.byLabel('Cafe\u0301 coder Résumé'), findsOne);
          expect(tester.getSize(find.byType(text.Text)).width, width);
        }
      }
    }
  });

  testWidgets('custom overflow respects the ellipsis width and inherits alignment', (tester) async {
    const sample = text.Text(
      text.TextContent.plain('Very long label'),
      ellipsis: text.TextEllipsis.start,
      textAlign: TextAlign.end,
    );
    for (final (limit, expected) in [(41.0, 0.0), (42.0, 42.0), (57.0, 56.0)]) {
      await pumpText(tester, sample, width: limit, loose: true);
      final width = tester.getSize(find.byType(text.Text)).width;
      expect(width, ahemWidth(expected));
    }
    await pumpText(
      tester,
      const text.Text(text.TextContent.plain(''), ellipsis: text.TextEllipsis.middle),
      loose: true,
    );
    expect(tester.getSize(find.byType(text.Text)).width, 0);
  });

  testWidgets('native end overflow accepts embedded content that custom truncation rejects', (tester) async {
    const span = TextSpan(
      children: [
        WidgetSpan(child: SizedBox.square(dimension: 10)),
        TextSpan(text: 'Title'),
      ],
    );
    await pumpText(tester, const text.Text(text.TextContent.rich(span), ellipsis: text.TextEllipsis.end));
    expect(tester.widget<Text>(find.byType(Text)).overflow, TextOverflow.ellipsis);
    await pumpText(tester, const text.Text(text.TextContent.rich(span), ellipsis: text.TextEllipsis.middle));
    expect(tester.takeException(), isUnsupportedError);
  });
}
