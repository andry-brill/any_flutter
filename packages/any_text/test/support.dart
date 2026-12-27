import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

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
          // Flutter's bundled test font gives each glyph exactly one em.
          style: const TextStyle(fontSize: 14, fontFamily: 'FlutterTest', color: Color(0xff000000)),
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
