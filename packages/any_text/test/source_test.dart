import 'package:any_text/any_text.dart' as text;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

class _DirectionLabel implements text.TextSource {
  const _DirectionLabel();

  @override
  text.TextContent resolve(BuildContext context) =>
      text.TextContent.plain(Directionality.of(context) == TextDirection.rtl ? 'R' : 'Left');
}

void main() {
  testWidgets('immediate content returns itself and inherited changes reselect a compact', (tester) async {
    const fallback = text.TextContent.plain('L');
    const sample = text.Text(_DirectionLabel(), compacts: [fallback]);
    await pumpText(tester, sample, width: 28);
    expect(fallback.resolve(tester.element(find.byType(text.Text))), same(fallback));
    expect(find.semantics.byLabel('L'), findsOne);
    await pumpText(tester, sample, width: 28, direction: TextDirection.rtl);
    expect(find.semantics.byLabel('R'), findsOne);
    expect(find.semantics.byLabel('L'), findsNothing);
  });

  testWidgets('build resolves every eligible occurrence once, including reused sources and compact endpoints', (
    tester,
  ) async {
    var calls = 0;
    final source = text.TextSource.builder((context) {
      calls++;
      return const text.TextContent.plain('Long label');
    });
    final sample = text.Text(source, compacts: [text.TextContent.stretched(source, source), source]);
    await pumpText(tester, sample, width: 300);
    expect(calls, 4);
    final box = tester.renderObject<RenderBox>(find.byType(text.Text));
    box.getMinIntrinsicWidth(double.infinity);
    box.getMaxIntrinsicWidth(double.infinity);
    box.getDryLayout(const BoxConstraints(maxWidth: 80));
    box.getDryBaseline(const BoxConstraints(maxWidth: 200), TextBaseline.alphabetic);
    await pumpText(tester, sample, width: 50);
    expect(find.semantics.byLabel('Long label'), findsOne);
    expect(calls, 4);
    await pumpText(tester, text.Text(source, maxLines: 2, compacts: [source]));
    expect(calls, 5);
  });

  testWidgets('deferred mixed pairs keep endpoint styles, modifiers and the complete spoken label', (tester) async {
    final end = text.TextSource.builder(
      (_) => const text.TextContent.rich(
        TextSpan(text: 'Ok'),
        modifiers: [text.LowercaseModifier(), text.PadModifier(minCharacters: 3)],
        style: TextStyle(fontSize: 20),
      ),
    );
    final pair = text.TextSource.builder(
      (_) => text.TextContent.stretched(
        const text.TextContent.plain('a'),
        end,
        modifiers: const [text.UppercaseModifier()],
      ),
    );
    await pumpText(tester, text.Text(pair), width: 75, loose: true);
    final box = tester.renderObject<RenderBox>(find.byType(text.Text));
    expect(box.getMaxIntrinsicWidth(double.infinity), ahemWidth(3 * 14 + 4 * 20));
    expect(box.size.width, 75);
    expect(find.semantics.byLabel('A  ok'), findsOne);
  });

  testWidgets('a source cannot return a pair as an endpoint', (tester) async {
    const label = text.TextContent.plain('x');
    final pair = text.TextSource.builder((_) => const text.TextContent.stretched(label, label));
    await pumpText(tester, text.Text(text.TextContent.stretched(label, pair)));
    expect(tester.takeException(), isUnsupportedError);
  });
}
