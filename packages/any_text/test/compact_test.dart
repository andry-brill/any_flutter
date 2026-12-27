import 'package:any_text/any_text.dart' as text;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  testWidgets('ordered compacts change with width and expose only the selected semantics', (tester) async {
    final semantics = tester.ensureSemantics();
    const sample = text.Text(
      text.TextContent.plain('Primary'),
      compacts: [text.TextContent.plain('Mid'), text.TextContent.plain('S')],
    );
    for (final (width, selected) in [(120.0, 'Primary'), (50.0, 'Mid'), (20.0, 'S'), (5.0, 'S'), (120.0, 'Primary')]) {
      await pumpText(tester, sample, width: width);
      for (final label in ['Primary', 'Mid', 'S']) {
        expect(find.semantics.byLabel(label), label == selected ? findsOne : findsNothing);
      }
      if (width == 5) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText() == 'S'),
        );
        expect(paragraph.overflow, TextOverflow.ellipsis);
        expect(paragraph.getMaxIntrinsicWidth(double.infinity), greaterThan(5));
        expect(paragraph.size.width, 5);
      }
      expect(tester.takeException(), isNull);
    }
    semantics.dispose();
  });

  testWidgets('a styled pair works as either the primary or a compact presentation', (tester) async {
    const pair = text.TextContent.stretched(
      text.TextContent.plain('Done'),
      text.TextContent.rich(
        TextSpan(
          text: '8',
          semanticsLabel: 'eight',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
    for (final sample in const [
      text.Text(pair),
      text.Text(text.TextContent.plain('Completed tasks'), compacts: [pair, text.TextContent.plain('8')]),
    ]) {
      await pumpText(tester, sample, width: 130, loose: true);
      expect(tester.getSize(find.byType(text.Text)).width, 130);
      expect(find.semantics.byLabel('Done  eight'), findsOne);
    }
  });

  testWidgets('mixed candidates respect run styles, source order and scaling', (tester) async {
    const sample = text.Text(
      text.TextContent.plain('Long primary name'),
      compacts: [
        text.TextContent.rich(TextSpan(text: 'Short', style: TextStyle(fontSize: 10))),
        text.TextContent.plain('X'),
      ],
    );
    for (final (scale, expected) in [(1.0, 'Short'), (1.5, 'X'), (1.0, 'Short')]) {
      await pumpText(tester, sample, width: 55, scale: scale);
      expect(find.semantics.byLabel(expected), findsOne);
    }
  });

  testWidgets('multiline ignores alternatives and does not normalize authored breaks', (tester) async {
    for (final lines in [2, null]) {
      await pumpText(
        tester,
        text.Text(
          text.TextContent.plain('A\n  B'),
          maxLines: lines,
          compacts: const [
            text.TextContent.stretched(text.TextContent.plain('ignored'), text.TextContent.plain('pair')),
          ],
        ),
      );
      final label = tester.widget<Text>(find.byType(Text));
      expect(label.maxLines, lines);
      expect(label.textSpan!.toPlainText(), 'A\n  B');
      expect(label.overflow, lines == null ? null : TextOverflow.ellipsis);
    }
  });

  testWidgets('stretched and custom truncation reject multiple lines', (tester) async {
    for (final sample in const [
      text.Text(text.TextContent.stretched(text.TextContent.plain('A'), text.TextContent.plain('B')), maxLines: null),
      text.Text(text.TextContent.plain('A'), ellipsis: text.TextEllipsis.start, maxLines: 2),
    ]) {
      await pumpText(tester, sample);
      expect(tester.takeException(), isUnsupportedError);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
