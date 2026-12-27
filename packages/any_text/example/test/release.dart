import 'package:any_text/any_text.dart' as text;
import 'package:flutter/widgets.dart';

Future<void> checkApp(List<Element> Function() elements, Future<void> Function(Element) tap) async {
  TextDirection sampleDirection() {
    final sample = elements().firstWhere((e) => e.widget is text.Text);
    if (sample.size!.isEmpty) throw StateError('Text preview has no size');
    return Directionality.of(sample);
  }

  if (sampleDirection() != TextDirection.ltr) throw StateError('Expected an LTR preview');
  await tap(elements().singleWhere((e) => e.widget.key == const Key('rtl')));
  if (sampleDirection() != TextDirection.rtl) throw StateError('Preview did not switch to RTL');
}
