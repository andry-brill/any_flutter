import 'dart:io';

import 'package:path/path.dart' as path;

import 'repository.dart';

List<String> widgetTestFiles(String library, {String app = 'example'}) {
  final native = nativeSuites[path.basename(library)] ?? const <String>{};
  final tests = <String>[];
  for (final root in [if (app == 'example') 'test', '$app/test']) {
    final directory = Directory('$library/$root');
    final files =
        directory
            .listSync(recursive: true, followLinks: false)
            .whereType<File>()
            .where((file) => file.path.endsWith('_test.dart'))
            .map((file) => Uri.file(path.relative(file.path, from: library)).toString())
            .where((file) => !native.contains(file))
            .toList()
          ..sort();
    for (final file in native.where((file) => file.startsWith('$root/'))) {
      if (!File('$library/$file').existsSync()) throw StateError('Missing native suite $library/$file');
      stdout.writeln('Native suite: $library/$file');
    }
    if (files.isEmpty) throw StateError('No tests in ${directory.path}');
    tests.addAll(files);
  }
  return tests;
}

// flutter_test runs the groups and reports their results when launched directly.
// Match Flutter's web test viewport and font. A normal web build starts the
// engine before main(), so the test font needs to be registered explicitly.
String widgetTestMain(List<String> tests, {Set<String> assets = const {}}) {
  final sdk = File(flutter).parent.parent;
  final fonts = sdk.uri.resolve('engine/src/flutter/third_party/web_test_fonts/lib/web_test_fonts.dart');
  return '''
import 'dart:ui' as ui;
import 'dart:ui_web' as ui_web;
import 'package:flutter_test/flutter_test.dart';
import r"$fonts";
${[for (final (i, file) in tests.indexed) 'import r"../../$file" as suite$i;'].join('\n')}

Future<void> main() async {
  final suite = Uri.base.queryParameters['suite'];
  if (const <String>{${assets.map((file) => 'r"$file"').join(', ')}}.contains(suite)) {
    // Allow the demo to read its bundled fonts and source assets.
    ui_web.TestEnvironment.setUp(const ui_web.TestEnvironment(
      disableFontFallbacks: true, keepSemanticsDisabledOnUpdate: true, defaultToTestUrlStrategy: true,
    ));
  } else {
    ui_web.TestEnvironment.setUp(const ui_web.TestEnvironment.flutterTester());
    final font = EmbeddedTestFont.flutterTest;
    await ui.loadFontFromList(font.data, fontFamily: font.fontFamily);
  }
  ui_web.debugOverrideDevicePixelRatio(3.0);
  ui.window.debugPhysicalSizeOverride = const ui.Size(2400, 1800);
${[for (final (i, file) in tests.indexed) '  if (suite == r"$file") { group(r"$file", suite$i.main); return; }'].join('\n')}
  throw StateError('Unknown suite: \$suite');
}
''';
}

// Read the pinned flutter_test console reporter. Require progress from every
// file and a final success line with only passing tests for this renderer.
class WidgetTestReport {
  WidgetTestReport(List<String> files) : _pending = files.toSet();

  final Set<String> _pending;
  int _hooks = 0;
  static final _line = RegExp(r'^\d+:\d+ \+(\d+)([^:]*): (.*)$');

  String? add(String message) {
    final match = _line.firstMatch(message);
    if (match == null) return null;
    final description = match[3]!;
    if (description == 'Some tests failed.' || description == 'All tests skipped.') return 'FAIL: $message';
    if (description == 'All tests passed!') {
      // The standalone flutter_test reporter counts successful setup and
      // teardown hooks in its total. Only report actual tests.
      final count = int.parse(match[1]!) - _hooks;
      if (count <= 0 || match[2]!.isNotEmpty) return 'FAIL: Expected only passing tests, got $message';
      if (_pending.isNotEmpty) return 'FAIL: No test results for ${_pending.join(', ')}';
      return count == 1 ? 'PASS: 1 test' : 'PASS: $count tests';
    }
    if (description.endsWith('(setUpAll)') || description.endsWith('(tearDownAll)')) {
      _hooks++;
    } else {
      _pending.removeWhere((file) => description.startsWith('$file '));
    }
    return null;
  }
}
