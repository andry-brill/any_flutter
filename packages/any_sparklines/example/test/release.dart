import 'package:any_sparklines/any_sparklines.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

Future<void> checkApp(List<Element> Function() elements, Future<void> Function(Element) tap) async {
  Element plot() => elements().firstWhere((e) => e.widget is SparklinesChart);
  SparklinesChart chart() => plot().widget as SparklinesChart;
  final original = chart().charts;
  await tap(plot());
  if (listEquals(chart().charts, original)) throw StateError('Gallery tap did not change the chart data');
  await tap(plot());
  if (!listEquals(chart().charts, original)) throw StateError('Gallery did not restore the original data');
}
