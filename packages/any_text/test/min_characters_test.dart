import 'package:any_text/any_text.dart' as text;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  testWidgets('silent padding counts graphemes after normalization', (tester) async {
    for (final (label, expected) in [
      ('e\u0301👍🏽', '  e\u0301👍🏽  '),
      ('A\n B', ' A B '),
      ('', ''),
      ('Ready', 'Ready'),
    ]) {
      await pumpText(
        tester,
        text.Text(text.TextContent.plain(label), modifiers: const [text.PadModifier(minCharacters: 4)]),
      );
      final span = tester.widget<Text>(find.byType(Text)).textSpan!;
      expect(span.toPlainText(includeSemanticsLabels: false), expected);
      expect(span.toPlainText(), expected.trim());
    }
  });

  testWidgets('a compact alternative can clear inherited padding', (tester) async {
    await pumpText(
      tester,
      const text.Text(
        text.TextContent.plain('A'),
        modifiers: [text.PadModifier(minCharacters: 4)],
        compacts: [text.TextContent.plain('B', modifiers: [])],
      ),
      width: 20,
    );
    expect(find.semantics.byLabel('B'), findsOne);
  });

  testWidgets('widget padding counts each stretched endpoint separately before compact selection', (tester) async {
    const sample = text.Text(
      text.TextContent.stretched(text.TextContent.plain('A'), text.TextContent.plain('BC')),
      modifiers: [text.PadModifier(minCharacters: 3, character: '·')],
      compacts: [text.TextContent.plain('X', modifiers: [])],
    );
    const paddedWidth = 11 * 14.0; // "··A··  ·BC·" in the test font.
    await pumpText(tester, sample, width: paddedWidth);
    final box = tester.renderObject<RenderBox>(find.byType(text.Text));
    expect(box.getMaxIntrinsicWidth(double.infinity), ahemWidth(paddedWidth));
    expect(find.semantics.byLabel('A  BC'), findsOne);
    await pumpText(tester, sample, width: paddedWidth - 1);
    expect(find.semantics.byLabel('X'), findsOne);
  });
}
