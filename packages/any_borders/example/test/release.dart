import 'package:any_borders_example/curved_borders.dart';
import 'package:any_borders_example/main.dart';
import 'package:material_ui/material_ui.dart';

Future<void> checkApp(List<Element> Function() elements, Future<void> Function(Element) tap) async {
  if (!elements().any((e) => e.widget is E)) throw StateError('No gallery tiles');
  final curves = elements().singleWhere(
    (e) => switch (e.widget) {
      IconButton(tooltip: 'Curves and breaks') => true,
      _ => false,
    },
  );
  await tap(curves);
  if (!elements().any((e) => e.widget is CurvedBorders && e.size != null && !e.size!.isEmpty)) {
    throw StateError('Curves page did not open');
  }
}
