import 'package:any_text/any_text.dart' as text;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  testWidgets('pairs fill loose widths before and after middle ellipsis', (tester) async {
    for (final direction in TextDirection.values) {
      for (final width in [300.0, 90.0, 10.0, 0.0]) {
        await pumpText(
          tester,
          const text.Text(
            text.TextContent.stretched(text.TextContent.plain('Beginning'), text.TextContent.plain('Ending')),
          ),
          width: width,
          loose: true,
          direction: direction,
        );
        final box = tester.renderObject<RenderBox>(find.byType(text.Text));
        expect(box.size.width, width);
        expect(box.getDryLayout(box.constraints), box.size);
      }
    }
    await pumpText(
      tester,
      const text.Text(text.TextContent.plain('Beginning Ending'), ellipsis: text.TextEllipsis.middle),
      width: 90,
      loose: true,
    );
    expect(tester.getSize(find.byType(text.Text)).width, inExclusiveRange(0, 90));
  });

  testWidgets('the final pair stays bounded even when no candidate fits', (tester) async {
    const label = text.Text(
      text.TextContent.plain('Much longer primary label'),
      compacts: [text.TextContent.stretched(text.TextContent.plain('Beginning'), text.TextContent.plain('Ending'))],
    );
    for (final width in [50.0, 0.0]) {
      await pumpText(tester, label, width: width, loose: true);
      final box = tester.renderObject<RenderBox>(find.byType(text.Text));
      expect(box.getMaxIntrinsicWidth(double.infinity), greaterThan(width));
      expect(box.size.width, width);
      final children = <RenderObject>[];
      final visible = <RenderObject>[];
      box.visitChildren(children.add);
      box.visitChildrenForSemantics(visible.add);
      expect(visible, [children.last]);
      if (width > 0) expect(find.semantics.byLabel('Beginning  Ending'), findsOne);
    }
  });

  testWidgets('rich pair preserves endpoint labels and scales once', (tester) async {
    const pair = text.Text(
      text.TextContent.stretched(
        text.TextContent.rich(TextSpan(text: 'Open', style: TextStyle(fontSize: 20))),
        text.TextContent.rich(TextSpan(text: '42', semanticsLabel: 'forty two')),
      ),
    );
    await pumpText(tester, pair);
    final height = tester.getSize(find.byType(text.Text)).height;
    await pumpText(tester, pair, scale: 2, direction: TextDirection.rtl, width: 500);
    expect(tester.getSize(find.byType(text.Text)).height, closeTo(height * 2, 1));
    expect(find.semantics.byLabel('Open  forty two'), findsOne);
  });

  testWidgets('mixed endpoints measure their own styles and keep the pair style for the gap', (tester) async {
    const pair = text.Text(
      text.TextContent.stretched(
        text.TextContent.rich(
          TextSpan(
            text: 'A',
            children: [TextSpan(text: 'B', style: TextStyle(fontSize: 24))],
          ),
          style: TextStyle(fontSize: 20),
        ),
        text.TextContent.plain('C', style: TextStyle(fontSize: 10)),
        style: TextStyle(fontSize: 16),
      ),
      style: TextStyle(fontSize: 12),
    );
    for (final direction in TextDirection.values) {
      await pumpText(tester, pair, direction: direction, loose: true);
      final box = tester.renderObject<RenderBox>(find.byType(text.Text));
      expect(box.getMaxIntrinsicWidth(double.infinity), ahemWidth(20 + 24 + 2 * 16 + 10));
      expect(box.getDryLayout(const BoxConstraints()).width, box.getMaxIntrinsicWidth(double.infinity));
      expect(box.getDryLayout(box.constraints), box.size);
      expect(find.semantics.byLabel('AB  C'), findsOne);
    }
  });

  testWidgets('nested pairs and embedded widgets are rejected on either side', (tester) async {
    const label = text.TextContent.plain('A');
    const nested = text.TextContent.stretched(label, label);
    const embedded = text.TextContent.rich(TextSpan(children: [WidgetSpan(child: SizedBox.shrink())]));
    for (final invalid in const [nested, embedded]) {
      for (final pair in [text.TextContent.stretched(invalid, label), text.TextContent.stretched(label, invalid)]) {
        await pumpText(tester, text.Text(pair));
        final error = tester.takeException();
        expect(error, isUnsupportedError);
        expect(error.toString(), contains(invalid == nested ? 'cannot be nested' : 'embedded widgets'));
        await tester.pumpWidget(const SizedBox());
      }
    }
  });
}
