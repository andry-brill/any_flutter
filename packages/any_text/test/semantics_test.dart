import 'package:flutter/gestures.dart';
import 'package:any_text/any_text.dart' as text;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  testWidgets('only the selected alternative receives taps and reports its label', (tester) async {
    final tapped = <String>[];
    final full = TapGestureRecognizer()..onTap = () => tapped.add('full');
    final short = TapGestureRecognizer()..onTap = () => tapped.add('short');
    addTearDown(full.dispose);
    addTearDown(short.dispose);
    final sample = text.Text(
      text.TextContent.rich(TextSpan(text: 'Reference', recognizer: full)),
      compacts: [text.TextContent.rich(TextSpan(text: 'Ref', recognizer: short))],
    );
    for (final width in [180.0, 55.0, 180.0]) {
      await pumpText(tester, sample, width: width);
      expect(find.semantics.byLabel(width == 55 ? 'Ref' : 'Reference'), findsOne);
      await tester.tapAt(tester.getTopLeft(find.byType(text.Text)) + const Offset(6, 6));
    }
    expect(tapped, ['full', 'short', 'full']);
    await pumpText(
      tester,
      text.Text(
        text.TextContent.rich(TextSpan(text: 'Link', recognizer: full)),
        ellipsis: text.TextEllipsis.start,
      ),
    );
    expect(tester.takeException(), isUnsupportedError);
  });

  testWidgets('an accessible override survives changes of renderer', (tester) async {
    const sample = text.Text(
      text.TextContent.plain('Payments received'),
      semanticsLabel: 'Paid',
      compacts: [text.TextContent.stretched(text.TextContent.plain('Total'), text.TextContent.plain('12'))],
    );
    for (final width in [350.0, 90.0]) {
      await pumpText(tester, sample, width: width);
      expect(find.semantics.byLabel('Paid'), findsOne);
      expect(find.semantics.byLabel('Total  12'), findsNothing);
    }
  });
}
