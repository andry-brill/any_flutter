import 'package:material_ui/material_ui.dart';

Future<void> checkApp(List<Element> Function() elements, Future<void> Function(Element) tap) async {
  bool shows(String label) => elements().map((e) => e.widget).whereType<Text>().any((w) => w.data == label);
  final samples = elements().map((e) => e.widget).whereType<SelectableText>().map((w) => w.data).toSet();
  if (!samples.containsAll(['3 minutes ago', '3 min ago', '3m ago', '3m'])) {
    throw StateError('Missing localized comparison: $samples');
  }
  final heading = elements().singleWhere(
    (e) => switch (e.widget) {
      Text(data: 'Relative time formats') => true,
      _ => false,
    },
  );
  final position = Scrollable.of(heading).position;
  Future<void> scrollTo(String label) async {
    for (var page = 0; page < 20 && !shows(label); page++) {
      position.jumpTo((position.pixels + position.viewportDimension).clamp(0.0, position.maxScrollExtent).toDouble());
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!shows(label)) throw StateError('Could not reach "$label"');
  }

  await scrollTo('1 Jan 2027');
  await tap(elements().singleWhere((e) => e.widget.key == const ValueKey('date-only-advance')));
  if (!shows('tomorrow')) throw StateError('The due date did not change to tomorrow');

  await scrollTo('Directional output');
  if (position.pixels <= 0) throw StateError('Last time examples were unreachable');
}
