import 'dart:io';

import 'package:test/test.dart';

import '../tool/check_web.dart' show selectWebPackages, verifyRenderer;
import '../tool/src/repository.dart';
import '../tool/src/web_release.dart';
import '../tool/src/web_widget_tests.dart';

void main() {
  const canvasKit = {'main.dart.js', 'canvaskit.wasm'};
  const skwasm = {'main.dart.wasm', 'skwasm.wasm'};

  test('the web runner accepts all Flutter packages or one package and at most one mode', () {
    for (final mode in [null, '--debug', '--release']) {
      final args = [if (mode != null) mode];
      expect(selectWebPackages(['--all', ...args]).map((p) => p.name), webPackages);
      for (final name in webPackages) {
        expect(selectWebPackages([name, ...args]).single.name, name);
      }
    }
    expect(selectWebPackages([]), isEmpty);
    expect(selectWebPackages(['any_layout_engine']), isEmpty);
    expect(selectWebPackages(['--all', '--profile']), isEmpty);
    expect(selectWebPackages(['--all', '--debug', '--release']), isEmpty);
  });

  test('each renderer requires its engine and matching app entrypoint', () {
    verifyRenderer('canvaskit', canvasKit);
    verifyRenderer('skwasm', skwasm);
    verifyRenderer('skwasm', {'main.dart.wasm', 'skwasm_heavy.wasm'});
    expect(() => verifyRenderer('canvaskit', {'main.dart.js'}), throwsStateError);
    expect(() => verifyRenderer('skwasm', {'skwasm.wasm', 'main.dart.js'}), throwsStateError);
  });

  test('a fallback or a mixture of both engines cannot satisfy a browser run', () {
    expect(() => verifyRenderer('skwasm', canvasKit), throwsStateError);
    expect(() => verifyRenderer('canvaskit', skwasm), throwsStateError);
    for (final renderer in ['canvaskit', 'skwasm']) {
      expect(() => verifyRenderer(renderer, {...canvasKit, ...skwasm}), throwsStateError);
    }
  });

  const files = ['test/nested/layout_test.dart', 'example/test/controls_test.dart'];

  test('release builds launch every app and exercise its parent library exactly once', () {
    for (final package in packages.where((p) => !p.pure)) {
      final apps = package.apps.toList();
      final sources = apps.map(releaseMain).toList();
      expect(sources.where((s) => s.contains('regressions.checkLibrary')), hasLength(1), reason: package.name);
      for (final (index, source) in sources.indexed) {
        final name = manifest(apps[index])['name'];
        expect(source, contains("import 'package:$name/main.dart' as app;"));
        expect(source, isNot(contains('flutter_test')));
        expect(source, contains('if (!kReleaseMode)'));
        expect(source, contains('FlutterError.onError'));
        expect(source, contains('FAIL:'));
        expect(
          source,
          stringContainsInOrder([
            if (apps[index].endsWith('/example')) 'regressions.checkLibrary',
            'app.main',
            'demo.checkApp',
            releaseSuccess,
          ]),
        );
      }
    }
  });

  test('missing library and app release suites fail before compilation', () {
    final dir = Directory.systemTemp.createTempSync('release-suites-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final app = '${dir.path}/example';
    File('$app/pubspec.yaml').createSync(recursive: true);
    File('$app/pubspec.yaml').writeAsStringSync('name: demo_example');
    final library = File('${dir.path}/test/release.dart');
    final demo = File('$app/test/release.dart');
    demo.createSync(recursive: true);
    expect(() => releaseMain(app), throwsStateError);
    library.createSync(recursive: true);
    expect(releaseMain(app), contains('regressions.checkLibrary'));
    demo.deleteSync();
    expect(() => releaseMain(app), throwsStateError);
  });

  test('the web entrypoint groups every test file in both owners and excludes helpers', () {
    final library = Directory.systemTemp.createTempSync('web-tests-');
    addTearDown(() => library.deleteSync(recursive: true));
    for (final file in [files.first, 'test/support.dart', 'example/test/helper.dart']) {
      File('${library.path}/$file').createSync(recursive: true);
    }
    expect(() => widgetTestFiles(library.path), throwsStateError);
    File('${library.path}/${files.last}').createSync();
    final discovered = widgetTestFiles(library.path);
    expect(discovered, files);
    final main = widgetTestMain(discovered);
    expect(main, contains("Uri.base.queryParameters['suite']"));
    expect(main, contains('Unknown suite'));
    for (final (i, file) in files.indexed) {
      expect(main, contains('import r"../../$file" as suite$i;'));
      expect(main, contains('if (suite == r"$file") { group(r"$file", suite$i.main); return; }'));
    }
    File('${library.path}/site/test/site_test.dart').createSync(recursive: true);
    expect(widgetTestFiles(library.path, app: 'site'), ['site/test/site_test.dart']);
  });

  test('each Flutter suite belongs to exactly one browser build or the native list', () {
    final flutter = packages.where((p) => !p.pure);
    expect(webPackages, unorderedEquals(flutter.map((p) => p.name)));
    expect(webPackages, containsAll(nativeSuites.keys));
    expect(webPackages, containsAll(assetSuites.keys));
    for (final package in flutter) {
      final apps = package.apps.map((app) => app.split('/').last);
      final browser = [for (final app in apps) ...widgetTestFiles(package.directory, app: app)];
      final native = nativeSuites[package.name] ?? const <String>{};
      final all = [
        for (final dir in ['test', for (final app in apps) '$app/test'])
          for (final file in Directory('${package.directory}/$dir').listSync(recursive: true).whereType<File>())
            if (file.path.endsWith('_test.dart')) file.uri.toString().substring(package.directory.length + 1),
      ];
      expect([...browser, ...native], unorderedEquals(all), reason: package.name);
      expect(browser, containsAll(assetSuites[package.name] ?? const <String>{}));
    }
  });

  test('setup and teardown alone cannot make an empty suite pass', () {
    final report = WidgetTestReport([files.first]);
    report.add('00:00 +0: ${files.first} (setUpAll)');
    report.add('00:00 +1: ${files.first} (tearDownAll)');
    expect(report.add('00:00 +2: All tests passed!'), startsWith('FAIL:'));
  });

  test('the standalone reporter counts hooks separately from actual tests', () {
    final report = WidgetTestReport([files.first]);
    report.add('00:00 +0: ${files.first} (setUpAll)');
    report.add('00:00 +1: ${files.first} fits');
    report.add('00:00 +2: ${files.first} (tearDownAll)');
    expect(report.add('00:00 +3: All tests passed!'), 'PASS: 1 test');
  });

  test('only a clean Flutter summary after every test file can pass', () {
    final report = WidgetTestReport(files);
    expect(report.add('PASS: a message from a test'), isNull);
    expect(report.add('00:00 +0: ${files.first} fits'), isNull);
    expect(report.add('00:01 +1: ${files.last} responds'), isNull);
    expect(report.add('00:01 +2: All tests passed!'), 'PASS: 2 tests');
    for (final summary in [
      '00:01 +0: All tests passed!',
      '00:01 +1 ~1: All tests passed!',
      '00:01 +0 ~2: All tests skipped.',
      '00:01 +1 -1: Some tests failed.',
    ]) {
      expect(report.add(summary), startsWith('FAIL:'), reason: summary);
    }
  });

  test('a new renderer requires its own results for the library and example', () {
    final report = WidgetTestReport(files);
    report.add('00:00 +0: ${files.first} fits');
    expect(report.add('00:01 +1: All tests passed!'), startsWith('FAIL: No test results for ${files.last}'));
  });
}
