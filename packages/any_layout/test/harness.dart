import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget frame(
  Widget child, {
  double? width,
  double? height,
  TextDirection direction = TextDirection.ltr,
  double scale = 1,
}) => MediaQuery(
  data: MediaQueryData(textScaler: TextScaler.linear(scale)),
  child: Directionality(
    textDirection: direction,
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(width: width, height: height, child: child),
    ),
  ),
);
Finder key(String value) => find.byKey(ValueKey(value));
Widget tile(String name, double width, [double height = 10]) =>
    SizedBox(key: ValueKey(name), width: width, height: height);
