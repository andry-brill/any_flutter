import 'package:any_treemap/any_treemap.dart';
import 'package:material_ui/material_ui.dart';

Future<void> checkApp(List<Element> Function() elements, Future<void> Function(Element) tap) async {
  TreemapChart<String> chart() => elements().map((e) => e.widget).whereType<TreemapChart<String>>().single;
  Element label(String text) => elements().firstWhere(
    (e) => switch (e.widget) {
      Text(:final data) => data == text,
      _ => false,
    },
  );

  final controller = chart().controller!;
  if (chart().transition != TreemapTransitions.standard) throw StateError('Missing initial transition');
  await tap(label('Animation'));
  if (chart().transition != null || !identical(chart().controller, controller)) {
    throw StateError('Animation toggle reset the chart or failed to disable transitions');
  }
  controller.zoomTo('spending-home');
  await WidgetsBinding.instance.endOfFrame;
  if (controller.focusKey?.sourceKey != 'spending-home' || label('Housing').size!.isEmpty) {
    throw StateError('Zoom did not show the housing label');
  }
  await tap(label('All spending'));
  if (controller.focusKey?.sourceKey != 'spending') throw StateError('Breadcrumb did not return to overview');
}
