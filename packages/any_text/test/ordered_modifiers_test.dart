import 'package:any_text/any_text.dart' as text;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

class _Edit extends text.TextModifier {
  const _Edit(this.edit, {super.priority});

  final void Function(text.ModifierText) edit;

  @override
  void apply(text.ModifierText value) => edit(value);
}

void main() {
  test(
    'higher priorities run first and ties keep declaration order without deduplicating or sorting the caller list',
    () {
      final events = <String>[];
      final repeated = _Edit((v) => events.add('repeat'));
      final modifiers = List<text.TextModifier>.unmodifiable([
        _Edit((v) => events.add('style'), priority: text.ModifierPriority.styling),
        _Edit((v) => events.add('font'), priority: text.ModifierPriority.typography),
        repeated,
        _Edit((v) => events.add(v.text), priority: 1),
        _Edit((v) => events.add('middle')),
        repeated,
        _Edit((v) => events.add('last'), priority: -1),
        text.WhitespaceModifier.collapse,
      ]);
      text.ModifierText.run(['a\n  b'], modifiers);
      expect(events, ['a b', 'repeat', 'middle', 'repeat', 'last', 'font', 'style']);
    },
  );

  test('the final explicit whitespace choice runs once at its declared priority and position', () {
    final seen = <String>[];
    final value = text.ModifierText.run(
      ['a\n  b'],
      [
        text.WhitespaceModifier.collapse,
        _Edit((v) => seen.add(v.text), priority: text.ModifierPriority.normalization),
        text.WhitespaceModifier.collapse,
        _Edit((v) => seen.add(v.text), priority: text.ModifierPriority.normalization),
        _Edit((v) => v.mapText((s) => '$s!'), priority: text.ModifierPriority.normalization + 1),
      ],
    );
    expect(seen, ['a\n  b!', 'a b!']);
    expect(value.text, 'a b!');
  });

  test('all priorities can edit text and styles, including at and after typography', () {
    final value = text.ModifierText.run(
      ['A', null, 'B'],
      [
        _Edit((v) {
          expect(v.editableRuns.map((run) => run.index), [0, 2]);
          v.editableRuns.last.text = 'C';
        }, priority: text.ModifierPriority.typography + 1),
        _Edit((v) {
          final last = v.editableRuns.last;
          last.text += 'D';
          last.style = last.style.copyWith(color: const Color(0xFF2196F3));
          v.surround(start: '!');
        }, priority: text.ModifierPriority.typography),
        _Edit((v) {
          expect(v.text, '!A\uFFFCCD');
          v.retainGraphemes((_, cluster) => cluster != 'D');
          v.mapText((s) => s.toLowerCase());
          final last = v.editableRuns.last;
          last.style = last.style.copyWith(fontWeight: FontWeight.bold);
        }, priority: text.ModifierPriority.styling),
      ],
    );
    expect(value.text, '!a\uFFFCc');
    final last = value.editableRuns.last;
    expect(last.style.color, const Color(0xFF2196F3));
    expect(last.style.fontWeight, FontWeight.bold);
    expect(() => last.style = const TextStyle(), throwsStateError);
    expect(() => last.text = 'D', throwsStateError);
    expect(() => value.mapText((s) => s), throwsStateError);
    expect(() => value.retainGraphemes((_, _) => true), throwsStateError);
    expect(() => value.surround(end: '?'), throwsStateError);
  });

  test('a failed modifier also ends the edit lifetime', () {
    late text.TextRun saved;
    final failing = _Edit((v) {
      saved = v.editableRuns.single;
      throw ArgumentError('failed');
    });
    expect(() => text.ModifierText.run(['A'], [failing]), throwsArgumentError);
    expect(() => saved.text = 'B', throwsStateError);
    expect(() => saved.style = const TextStyle(), throwsStateError);
  });

  testWidgets('repeated spans have independent edits and preserve metadata and child inheritance', (tester) async {
    const shared = TextSpan(text: 'B', semanticsLabel: 'Bravo', locale: Locale('fr'));
    const source = TextSpan(
      text: 'A',
      style: TextStyle(color: const Color(0xFF4CAF50)),
      children: [shared, shared],
    );
    await pumpText(
      tester,
      text.Text(
        const text.TextContent.rich(source),
        modifiers: [
          _Edit((v) {
            for (final run in v.editableRuns) {
              if (run.index == 0) run.style = run.style.copyWith(color: const Color(0xFFF44336));
              if (run.index == 1) run.style = run.style.copyWith(fontWeight: FontWeight.bold);
            }
          }, priority: text.ModifierPriority.styling),
        ],
      ),
    );
    final span = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
    expect(span.style!.color, const Color(0xFF4CAF50));
    expect(span.children![0].style!.color, const Color(0xFFF44336));
    expect(span.children![1].style!.fontWeight, FontWeight.bold);
    expect((span.children![1] as TextSpan).locale, const Locale('fr'));
    expect(span.children![2], same(shared));
    expect(span.toPlainText(), 'ABravoBravo');
    expect(shared.style, isNull);
  });

  testWidgets('a required style changes fit after local overrides and only runs once per candidate', (tester) async {
    final calls = <String>[];
    final size = _Edit((v) {
      calls.add(v.text);
      for (final run in v.editableRuns) {
        run.style = run.style.copyWith(fontSize: 20);
      }
    }, priority: text.ModifierPriority.styling);
    final sample = text.Text(
      const text.TextContent.plain('ab'),
      modifiers: const [text.UppercaseModifier()],
      requiredModifiers: [size],
      compacts: const [text.TextContent.plain('c', modifiers: [])],
    );
    await pumpText(tester, sample, width: 30, loose: true);
    final box = tester.renderObject<RenderBox>(find.byType(text.Text));
    expect(box.getMaxIntrinsicWidth(double.infinity), ahemWidth(40));
    expect(box.size.width, 20);
    expect(box.getDryLayout(box.constraints), box.size);
    expect(box.getDryBaseline(box.constraints, TextBaseline.alphabetic), isNotNull);
    expect(find.semantics.byLabel('c'), findsOne);
    await pumpText(tester, sample, width: 40, loose: true);
    expect(find.semantics.byLabel('AB'), findsOne);
    expect(calls, ['AB', 'c']);
  });

  testWidgets('required modifiers compose from widget through pair to label even with a local empty list', (
    tester,
  ) async {
    final events = <String>[];
    _Edit record(String source) =>
        _Edit((value) => events.add('$source ${value.text}'), priority: text.ModifierPriority.styling);
    await pumpText(
      tester,
      text.Text(
        text.TextContent.stretched(
          text.TextContent.plain('a', requiredModifiers: [record('plain')], modifiers: const []),
          text.TextContent.rich(const TextSpan(text: 'b'), requiredModifiers: [record('rich')]),
          requiredModifiers: [record('pair')],
          modifiers: [record('user')],
        ),
        requiredModifiers: [record('widget')],
      ),
    );
    expect(events, ['widget a', 'pair a', 'plain a', 'widget b', 'pair b', 'rich b', 'user b']);
  });

  testWidgets('a preserved endpoint keeps its whitespace, protected glyph and speech when the other changes late', (
    tester,
  ) async {
    await pumpText(
      tester,
      const text.Text(
        text.TextContent.stretched(
          text.TextContent.plain('a'),
          text.TextContent.rich(
            TextSpan(
              children: [
                TextSpan(text: 'B  ', semanticsLabel: 'Bravo'),
                text.ProtectedTextSpan(text: 'i'),
              ],
            ),
            modifiers: [text.WhitespaceModifier.preserve],
          ),
        ),
        modifiers: [text.UppercaseModifier(priority: text.ModifierPriority.styling)],
      ),
    );
    expect(find.semantics.byLabel('A  Bravoi'), findsOne);
    expect(
      tester.renderObject<RenderBox>(find.byType(text.Text)).getMaxIntrinsicWidth(double.infinity),
      ahemWidth(7 * 14),
    );
  });

  testWidgets('each stretched endpoint runs its complete list once before the next endpoint', (tester) async {
    final events = <String>[];
    await pumpText(
      tester,
      text.Text(
        const text.TextContent.stretched(text.TextContent.plain('a'), text.TextContent.plain('b')),
        modifiers: [
          _Edit((v) {
            events.add('late ${v.text}');
            v.mapText((s) => '$s!');
          }, priority: text.ModifierPriority.styling),
          _Edit((v) {
            events.add('early ${v.text}');
            v.mapText((s) => s.toUpperCase());
          }),
        ],
      ),
    );
    expect(find.semantics.byLabel('A!  B!'), findsOne);
    final box = tester.renderObject<RenderBox>(find.byType(text.Text));
    expect(box.getMaxIntrinsicWidth(double.infinity), ahemWidth(6 * 14));
    expect(box.getDryLayout(box.constraints), box.size);
    expect(events, ['early a', 'late A', 'early b', 'late B']);
  });
}
