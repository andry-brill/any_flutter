import 'package:material_ui/material_ui.dart';

Future<void> checkApp(List<Element> Function() elements, Future<void> Function(Element) tap) async {
  final binding = WidgetsBinding.instance;
  Future<void> finishMenuAnimation() async {
    while (binding.transientCallbackCount != 0) {
      await binding.endOfFrame;
    }
  }

  bool has(String key) => elements().any((e) => e.widget.key == ValueKey(key));
  if (!has('en-localized') || !has('en-narrow')) throw StateError('Missing English samples');
  await tap(elements().singleWhere((e) => e.widget.key == const ValueKey('comparison-locale')));
  await finishMenuAnimation();
  await tap(
    elements().lastWhere(
      (e) => switch (e.widget) {
        Text(data: 'German (de)') => true,
        _ => false,
      },
    ),
  );
  await finishMenuAnimation();
  if (!has('de-localized') || !has('de-narrow') || has('en-localized')) {
    throw StateError('The locale selector did not update both columns');
  }
}
