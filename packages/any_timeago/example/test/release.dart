import 'package:material_ui/material_ui.dart';

Future<void> checkApp(List<Element> Function() elements, Future<void> Function(Element) _) async {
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
  // The demo is a read-only list. Scroll until the final live examples are built.
  for (var page = 0; page < 20 && !shows('Directional output'); page++) {
    position.jumpTo((position.pixels + position.viewportDimension).clamp(0.0, position.maxScrollExtent).toDouble());
    await WidgetsBinding.instance.endOfFrame;
  }
  if (position.pixels <= 0 || !shows('Directional output')) throw StateError('Last time examples were unreachable');
}
