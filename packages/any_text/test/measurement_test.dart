import 'package:any_text/any_text.dart' as text;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  testWidgets('stretched candidates support constrained, intrinsic and speculative layout', (tester) async {
    final semantics = tester.ensureSemantics();
    const sample = text.Text(
      text.TextContent.plain('Primary is too wide'),
      compacts: [
        text.TextContent.stretched(text.TextContent.plain('A'), text.TextContent.plain('B')),
        text.TextContent.plain('X'),
      ],
    );
    await pumpText(
      tester,
      const IntrinsicHeight(
        child: IntrinsicWidth(
          child: Baseline(baseline: 20, baselineType: TextBaseline.alphabetic, child: sample),
        ),
      ),
      width: 100,
    );
    expect(find.semantics.byLabel('A  B'), findsOne);
    final stretched = tester.renderObject<RenderBox>(
      find.descendant(
        of: find.byType(text.Text),
        matching: find.byWidgetPredicate((widget) => widget is LeafRenderObjectWidget && widget is! RichText),
      ),
    );
    expect(stretched.size.width, 100);
    final box = tester.renderObject<RenderBox>(find.byType(text.Text));
    final originalSize = box.size;
    expect(box.getDryLayout(const BoxConstraints(maxWidth: 30)).width, lessThanOrEqualTo(30));
    expect(box.getDryBaseline(const BoxConstraints(maxWidth: 30), TextBaseline.alphabetic), isNotNull);
    expect(box.size, originalSize);
    expect(find.semantics.byLabel('A  B'), findsOne);

    await pumpText(tester, sample, width: 30);
    expect(find.semantics.byLabel('X'), findsOne);
    await pumpText(tester, const UnconstrainedBox(child: IntrinsicWidth(child: sample)), width: 300);
    expect(find.semantics.byLabel('Primary is too wide'), findsOne);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('speculative layout leaves the painted size and baseline unchanged', (tester) async {
    await pumpText(
      tester,
      const Baseline(
        baseline: 40,
        baselineType: TextBaseline.alphabetic,
        child: text.Text(text.TextContent.stretched(text.TextContent.plain('Left'), text.TextContent.plain('Right'))),
      ),
      loose: true,
    );
    final box = tester.renderObject<RenderBox>(find.byType(text.Text));
    final before = box.size;
    final baseline = 40 - (tester.getTopLeft(find.byType(text.Text)).dy - tester.getTopLeft(find.byType(Baseline)).dy);
    expect(box.getDryLayout(const BoxConstraints()).width, box.getMaxIntrinsicWidth(double.infinity));
    expect(box.getDryLayout(const BoxConstraints(maxWidth: 90)).width, 90);
    expect(box.getDryBaseline(box.constraints, TextBaseline.alphabetic), closeTo(baseline, .001));
    expect(box.size, before);
  });
}
