import 'package:any_sparklines/any_sparklines.dart';
import 'package:material_ui/material_ui.dart';

Future<void> checkApp(List<Element> Function() elements, Future<void> Function(Element) tap) async {
  SparklinesChart chart() => elements().map((e) => e.widget).whereType<SparklinesChart>().first;
  Iterable<Element> switches() => elements().where((e) => e.widget is Switch);
  if (!chart().animate || !chart().crop) throw StateError('Expected both options to be enabled');
  await tap(switches().first);
  if (chart().animate || !chart().crop) throw StateError('Animation switch did not update the chart independently');
  await tap(switches().last);
  if (chart().crop || chart().animate) throw StateError('Crop switch did not update the chart');
}
