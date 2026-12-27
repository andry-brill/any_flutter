import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// CanvasKit reports fractional Ahem advances (e.g. 41.9998 for three
// 14 px glyphs). Keep exact comparisons for the VM and all zero widths.
Matcher ahemWidth(num expected) => kIsWeb && expected != 0 ? closeTo(expected, .001) : equals(expected);

Future<void> pumpText(
  WidgetTester tester,
  Widget text, {
  double width = 200,
  double scale = 1,
  TextDirection direction = TextDirection.ltr,
  bool loose = false,
}) async {
  await tester.pumpWidget(
    Directionality(
      textDirection: direction,
      child: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: DefaultTextStyle(
          style: const TextStyle(fontSize: 14, fontFamily: 'Ahem', color: Color(0xff000000)),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: loose ? 0 : width, maxWidth: width),
              child: text,
            ),
          ),
        ),
      ),
    ),
  );
}
