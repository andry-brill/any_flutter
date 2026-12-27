import 'dart:io';

import 'repository.dart';

const releaseSuccess = 'PASS: release regressions and app interaction';

// Compile against each app's own resolution and assets. Only its example runs
// the parent library regressions. A separate site exercises its own main().
String releaseMain(String app) {
  final example = app.endsWith('/example');
  for (final file in [if (example) '$app/../test/release.dart', '$app/test/release.dart']) {
    if (!File(file).existsSync()) throw StateError('Missing release suite $file');
  }
  final name = manifest(app)['name'];
  return '''
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:$name/main.dart' as app;
import '../test/release.dart' as demo;
${example ? "import '../../test/release.dart' as regressions;" : ''}

Future<void> main() async {
  try {
    if (!kReleaseMode) throw StateError('Release checks require a release build');
    WidgetsFlutterBinding.ensureInitialized();
    FlutterError.onError = (details) => print('FAIL: \$details\\n\${details.stack}');
    ${example ? 'await Future<void>.sync(regressions.checkLibrary);' : ''}
    await Future<void>.sync(app.main);
    await WidgetsBinding.instance.endOfFrame;
    await demo.checkApp(elements, tap);
    await WidgetsBinding.instance.endOfFrame;
    print('$releaseSuccess');
  } catch (error, stack) {
    print('FAIL: \$error\\n\$stack');
  }
}
''' +
      _interaction;
}

// Use normal Flutter hit testing, gestures and frames. The automated widget
// test binding and its finders assume a debug build.
const _interaction = r'''
List<Element> elements() {
  final result = <Element>[];
  void visit(Element e) {
    result.add(e);
    e.visitChildren(visit);
  }
  visit(WidgetsBinding.instance.rootElement!);
  return result;
}

int _pointer = 0;
Future<void> tap(Element target) async {
  final binding = WidgetsBinding.instance;
  await Scrollable.ensureVisible(target, alignment: .5);
  await binding.endOfFrame;
  final box = target.findRenderObject() as RenderBox;
  if (!box.attached || box.size.isEmpty) throw StateError('Invisible tap target');
  final point = box.localToGlobal(box.size.center(Offset.zero));
  _pointer++;
  binding.handlePointerEvent(PointerDownEvent(pointer: _pointer, position: point));
  binding.handlePointerEvent(PointerUpEvent(pointer: _pointer, position: point));
  await binding.endOfFrame;
  await binding.endOfFrame;
}
''';
