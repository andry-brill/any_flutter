import 'package:any_text/any_text.dart' as text;
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

class _Observe extends text.TextModifier {
  const _Observe(this.onApply);
  final void Function(String) onApply;

  @override
  void apply(text.ModifierText value) => onApply(value.text);
}

void main() {
  const upper = text.UppercaseModifier();
  const lower = text.LowercaseModifier();
  const pad = text.PadModifier(minCharacters: 3, character: 'z', start: 2, end: 1);

  test('custom modifiers default to zero and whitespace uses the normalization priority', () {
    final text.TextModifier custom = _Observe((_) {});
    expect(custom.priority, text.ModifierPriority.content);
    expect(text.WhitespaceModifier.collapse.priority, text.ModifierPriority.normalization);
    expect(text.WhitespaceModifier.preserve.priority, text.ModifierPriority.normalization);
    expect(
      [
        text.ModifierPriority.normalization,
        text.ModifierPriority.content,
        text.ModifierPriority.typography,
        text.ModifierPriority.styling,
      ],
      [1000, 0, -1000, -2000],
    );
  });

  test('built-in priorities control casing and padding and participate in equality', () {
    const modifiers = [
      text.UppercaseModifier(priority: 10),
      text.PadModifier(minCharacters: 3, character: 'z', priority: -10),
      text.LowercaseModifier(priority: 20),
    ];
    expect(text.ModifierText.run(['Ok'], modifiers).text, 'zOKz');
    expect(modifiers[0], isNot(upper));
    expect(modifiers[1], isNot(const text.PadModifier(minCharacters: 3, character: 'z')));
    expect(modifiers[2], isNot(lower));
    expect(text.UppercaseModifier(priority: 10), modifiers[0]);
    expect(text.UppercaseModifier(priority: 10).hashCode, modifiers[0].hashCode);
  });

  test('runs in order, including repeated modifiers and previously added decorations', () {
    final a = text.ModifierText.run(['Ok'], [pad, upper, lower, upper]);
    final b = text.ModifierText.run(['Ok'], [upper, pad]);
    expect(a.text, 'ZZOKZ');
    expect(b.text, 'zzOKz');
    expect(a.runAt(0), 'OK');
    expect(
      text.ModifierText.run(['a'], [const text.PadModifier(minCharacters: 2, character: '👩🏽‍💻', end: 0)]).text,
      '👩🏽‍💻a',
    );
    expect(
      text.ModifierText.run(['a'], [const text.PadModifier(minCharacters: 2, character: '\u2009', start: 0)]).text,
      'a\u2009',
    );
    expect(text.ModifierText.run(['a'], [const text.PadModifier(minCharacters: 0)]).text, 'a');
    expect(text.PadModifier(minCharacters: 3, character: 'z', start: 2, end: 1), pad);
    expect(text.UppercaseModifier(), upper);
    expect(text.LowercaseModifier(), lower);
  });

  test('invalid pad parameters are rejected when applied', () {
    for (final modifier in const [
      text.PadModifier(minCharacters: -1),
      text.PadModifier(minCharacters: 1, start: -1),
      text.PadModifier(minCharacters: 1, end: -1),
      text.PadModifier(minCharacters: 1, character: ''),
      text.PadModifier(minCharacters: 1, character: 'ab'),
    ]) {
      expect(() => text.ModifierText.run(['x'], [modifier]), throwsArgumentError);
    }
  });

  testWidgets('asymmetric padding is logical, quiet and measured after normalization', (tester) async {
    for (final direction in TextDirection.values) {
      await pumpText(
        tester,
        const text.Text(
          text.TextContent.plain('a\n  b'),
          modifiers: [
            upper,
            text.PadModifier(minCharacters: 4, character: '·', start: 2),
          ],
        ),
        direction: direction,
        loose: true,
      );
      final span = tester.widget<Text>(find.byType(Text)).textSpan!;
      expect(span.toPlainText(includeSemanticsLabels: false), '··A B·');
      expect(span.toPlainText(), 'A B');
      expect(find.semantics.byLabel('A B'), findsOne);
    }
  });

  testWidgets('rich text keeps explicit speech, actions, inline widgets and unchanged subtrees', (tester) async {
    final tap = TapGestureRecognizer();
    addTearDown(tap.dispose);
    const fixed = TextSpan(text: 'OK');
    const embedded = WidgetSpan(child: SizedBox.shrink());
    final source = TextSpan(
      text: 'Title',
      children: [
        fixed,
        embedded,
        TextSpan(
          text: 'link',
          style: const TextStyle(color: const Color(0xFFF44336)),
          recognizer: tap,
          semanticsLabel: 'Visit',
          locale: const Locale('de'),
        ),
      ],
    );
    await pumpText(tester, text.Text(text.TextContent.rich(source), modifiers: const [upper]));
    final result = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
    expect(result.text, 'TITLE');
    expect(result.children![0], same(fixed));
    expect(result.children![1], same(embedded));
    final link = result.children!.last as TextSpan;
    expect(link.text, 'LINK');
    expect(link.style!.color, const Color(0xFFF44336));
    expect(link.recognizer, same(tap));
    expect(link.semanticsLabel, 'Visit');
    expect(link.locale, const Locale('de'));
    expect(source.text, 'Title');
  });

  testWidgets('each candidate is modified once and measured at its transformed size', (tester) async {
    final observed = <String>[];
    final sample = text.Text(
      const text.TextContent.plain('a'),
      modifiers: [_Observe(observed.add), pad],
      compacts: const [
        text.TextContent.plain('MiD', modifiers: [lower]),
        text.TextContent.plain('B', modifiers: []),
      ],
    );
    for (final (width, expected) in [(120.0, 'a'), (50.0, 'mid'), (20.0, 'B')]) {
      await pumpText(tester, sample, width: width);
      expect(find.semantics.byLabel(expected), findsOne);
    }
    final before = observed.length;
    final box = tester.renderObject<RenderBox>(find.byType(text.Text));
    expect(box.getMaxIntrinsicWidth(double.infinity), ahemWidth(98));
    box.getDryLayout(const BoxConstraints(maxWidth: 80));
    expect(observed, List.filled(before, 'a'));
    expect(before, greaterThan(0));
  });

  testWidgets('both endpoints inherit the pair list and run it once after normalization', (tester) async {
    final calls = <String>[];
    await pumpText(
      tester,
      text.Text(
        text.TextContent.stretched(
          const text.TextContent.rich(TextSpan(text: 'one\n')),
          const text.TextContent.plain(' Two'),
          modifiers: [
            upper,
            const text.PadModifier(minCharacters: 5, character: '·'),
            _Observe(calls.add),
          ],
        ),
        modifiers: const [lower],
      ),
      width: 25,
    );
    final box = tester.renderObject<RenderBox>(find.byType(text.Text));
    box.getMaxIntrinsicWidth(double.infinity);
    box.getDryLayout(const BoxConstraints(maxWidth: 120));
    expect(calls, ['·ONE ·', '· TWO·']);
    expect(find.semantics.byLabel('ONE    TWO'), findsOne);
    await pumpText(
      tester,
      const text.Text(
        text.TextContent.stretched(text.TextContent.plain('ONE'), text.TextContent.plain('Two')),
        modifiers: [lower],
      ),
    );
    expect(find.semantics.byLabel('one  two'), findsOne);
  });

  testWidgets('each endpoint can replace or clear the entire list including padding', (tester) async {
    final calls = <String>[];
    final pair = text.TextContent.stretched(
      const text.TextContent.plain('Go', modifiers: []),
      text.TextContent.rich(const TextSpan(text: 'Ok'), modifiers: [pad, lower, _Observe(calls.add)]),
      modifiers: const [upper, pad],
    );
    await pumpText(tester, text.Text(pair), loose: true);
    final box = tester.renderObject<RenderBox>(find.byType(text.Text));
    // Two letters, two separating spaces, and five decorated characters.
    expect(box.getMaxIntrinsicWidth(double.infinity), ahemWidth(9 * 14));
    expect(calls, ['zzokz']);
    expect(find.semantics.byLabel('Go  ok'), findsOne);

    final sample = text.Text(pair, compacts: const [text.TextContent.plain('Short')]);
    await pumpText(tester, sample, width: 125);
    expect(find.semantics.byLabel('Short'), findsOne);
    await pumpText(tester, sample, width: 126);
    expect(find.semantics.byLabel('Go  ok'), findsOne);
  });

  testWidgets('case expansion changes the count seen by subsequent padding', (tester) async {
    // A subscript iota becomes a separate capital iota on uppercasing.
    await pumpText(tester, const text.Text(text.TextContent.plain('α\u0345'), modifiers: [upper, pad]));
    final span = tester.widget<Text>(find.byType(Text)).textSpan!;
    expect(span.toPlainText(includeSemanticsLabels: false), 'zzΑΙz');
    expect(span.toPlainText(), 'ΑΙ');
  });
}
