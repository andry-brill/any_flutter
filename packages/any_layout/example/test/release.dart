import 'package:any_layout/any_layout.dart' as layout;
import 'package:material_ui/material_ui.dart';

Future<void> checkApp(List<Element> Function() elements, Future<void> Function(Element) tap) async {
  final toggle = elements().singleWhere((e) => e.widget.key == const ValueKey('toggle-categories'));
  await tap(toggle);
  final wrap = elements().lastWhere((e) => e.widget is layout.Wrap);
  final box = wrap.findRenderObject() as layout.RenderLayoutBox;
  final expanded = elements().map((e) => e.widget).whereType<Text>().any((w) => w.data == 'Collapse');
  if (!expanded || box.resolvedRuns.length < 2) throw StateError('Categories did not expand into multiple runs');
}
