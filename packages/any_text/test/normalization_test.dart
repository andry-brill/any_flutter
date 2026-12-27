import 'package:any_text/any_text.dart' as text;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  test('normalization crosses nested runs and retains spaces around icons', () {
    final normalize = text.WhitespaceModifier.collapse.startSequence();
    expect(normalize('  A\r\n '), ' A ');
    expect(normalize(''), '');
    expect(normalize('\u2028 \u2029B\u00a0C\u202fD\t '), 'B\u00a0C\u202fD\t ');
    normalize(null);
    expect(normalize('  icon'), ' icon');
  });

  testWidgets('normalization preserves authored runs, locale and semantics', (tester) async {
    const source = TextSpan(
      text: 'A\r ',
      children: [
        TextSpan(
          children: [
            TextSpan(
              text: '\n  B',
              style: TextStyle(fontWeight: FontWeight.bold),
              locale: Locale('fr'),
              semanticsLabel: 'Bravo',
            ),
          ],
        ),
      ],
    );
    for (final normalize in [true, false]) {
      await pumpText(
        tester,
        text.Text(text.TextContent.rich(source), modifiers: [if (!normalize) text.WhitespaceModifier.preserve]),
      );
      final span = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
      expect(span.toPlainText(includeSemanticsLabels: false), normalize ? 'A B' : 'A\r \n  B');
      final nested = (span.children!.single as TextSpan).children!.single as TextSpan;
      expect(nested.style!.fontWeight, FontWeight.bold);
      expect(nested.locale, const Locale('fr'));
      expect(nested.semanticsLabel, 'Bravo');
    }
  });

  testWidgets(
    'whitespace policy follows line count, survives clearing user modifiers, and accepts explicit overrides',
    (tester) async {
      const label = 'a \n b';
      for (final (lines, modifiers, expected) in <(int?, List<text.TextModifier>, String)>[
        (1, const [], 'a b'),
        (1, const [text.WhitespaceModifier.preserve], label),
        (2, const [], label),
        (null, const [text.WhitespaceModifier.collapse], 'a b'),
        (1, const [text.WhitespaceModifier.collapse, text.WhitespaceModifier.preserve], label),
      ]) {
        await pumpText(tester, text.Text(const text.TextContent.plain(label), modifiers: modifiers, maxLines: lines));
        expect(tester.widget<Text>(find.byType(Text)).textSpan!.toPlainText(), expected);
      }
    },
  );

  testWidgets('collapse resets at protected glyphs and embedded widgets', (tester) async {
    const glyph = text.ProtectedTextSpan(text: 'i');
    const embedded = WidgetSpan(child: SizedBox.shrink());
    const source = TextSpan(
      children: [
        TextSpan(text: 'A  '),
        glyph,
        TextSpan(text: '  B\n'),
        embedded,
        TextSpan(text: '\n C'),
      ],
    );
    await pumpText(
      tester,
      const text.Text(text.TextContent.rich(source), modifiers: [text.LowercaseModifier(), text.UppercaseModifier()]),
    );
    final span = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
    expect(span.toPlainText(), 'A i B \uFFFC C');
    expect(span.children![1], same(glyph));
    expect(span.children![3], same(embedded));
  });

  testWidgets('each pair endpoint starts an independent normalization sequence', (tester) async {
    await pumpText(
      tester,
      const text.Text(text.TextContent.stretched(text.TextContent.plain('A\n  B'), text.TextContent.plain('C\u2028D'))),
    );
    expect(find.semantics.byLabel('A B  C D'), findsOne);
  });
}
