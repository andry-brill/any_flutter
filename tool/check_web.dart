import 'dart:async';
import 'dart:io';

import 'package:browser_launcher/browser_launcher.dart';
import 'package:shelf/shelf_io.dart';
import 'package:shelf_static/shelf_static.dart';

import 'src/repository.dart';
import 'src/web_release.dart';
import 'src/web_widget_tests.dart';

List<Package> selectWebPackages(List<String> args) {
  if (args.isEmpty || args.length > 2 || (args.length == 2 && !const ['--debug', '--release'].contains(args.last))) {
    return [];
  }
  return packages.where((p) => !p.pure && (args.first == '--all' || args.first == p.name)).toList();
}

Future<void> main(List<String> args) async {
  final selected = selectWebPackages(args);
  if (selected.isEmpty) {
    stderr.writeln('Usage: dart run tool/check_web.dart <--all|${webPackages.join('|')}> [--debug|--release]');
    exitCode = 64;
    return;
  }
  for (final package in selected) {
    await _checkPackage(package, debug: !args.contains('--release'), release: !args.contains('--debug'));
  }
}

Future<void> _checkPackage(Package package, {required bool debug, required bool release}) async {
  for (final app in package.apps) {
    if (debug) {
      final tests = widgetTestFiles(package.directory, app: app.split('/').last);
      await _buildAndRun(app, tests: tests, assets: assetSuites[package.name] ?? const {});
    }
    if (release) {
      await _buildAndRun(app);
    }
  }
}

Future<void> _buildAndRun(String app, {List<String>? tests, Set<String> assets = const {}}) async {
  final output = tests == null ? 'build/web-regressions' : 'build/web-check';
  final target = tests == null ? 'build/web_release_main.dart' : 'build/web_test_main.dart';
  final source = tests == null ? releaseMain(app) : widgetTestMain(tests, assets: assets);
  File? entrypoint;

  // A Wasm build also contains the JavaScript build. Select one explicitly
  // per launch, keeping the test loader out of the published example.
  final bootstrap = File('$app/web/flutter_bootstrap.js')..createSync(exclusive: true);
  try {
    entrypoint = File('$app/$target')..createSync(recursive: true, exclusive: true);
    entrypoint.writeAsStringSync(source);
    bootstrap.writeAsStringSync('''
{{flutter_js}}
{{flutter_build_config}}
_flutter.loader.load({config: {renderer: new URLSearchParams(location.search).get('renderer')}});
''');
    await run(app, flutter, [
      'build',
      'web',
      tests == null ? '--release' : '--debug',
      '--wasm',
      '--no-pub',
      '--no-web-resources-cdn',
      '--output=$output',
      '--target=$target',
    ]);
  } finally {
    bootstrap.deleteSync();
    entrypoint?.deleteSync();
  }

  await checkRenderers('$app/$output', tests: tests);
}

Future<void> checkRenderers(String directory, {List<String>? tests}) async {
  Future<void> runRenderer(String renderer) async {
    stdout.writeln('Running $directory with $renderer');
    try {
      await checkRenderer(directory, renderer, tests: tests);
    } catch (error, stack) {
      stderr.writeln('[$renderer] $error\n$stack');
      exitCode = 1;
    }
  }

  await Future.wait([runRenderer('canvaskit'), runRenderer('skwasm')]);
}

Future<void> checkRenderer(
  String directory,
  String renderer, {
  List<String>? tests,
  Duration timeout = const Duration(minutes: 3),
}) async {
  final files = <String>{};
  final serveFile = createStaticHandler(directory, defaultDocument: 'index.html');
  final server = await serve(
    (request) async {
      final response = await serveFile(request);
      if (response.statusCode == 200 && request.url.pathSegments.isNotEmpty) {
        files.add(request.url.pathSegments.last);
      }
      // Allow Skwasm to use workers and shared memory on loopback.
      return response.change(
        headers: const {'Cross-Origin-Opener-Policy': 'same-origin', 'Cross-Origin-Embedder-Policy': 'require-corp'},
      );
    },
    InternetAddress.loopbackIPv4,
    0,
  );
  try {
    final chrome = await Chrome.startWithDebugPort(
      ['about:blank'],
      headless: true,
      additionalArguments: ['--enable-unsafe-swiftshader', if (tests == null) '--window-size=1280,1000'],
    );
    try {
      final url = 'http://127.0.0.1:${server.port}/?renderer=$renderer';
      await _runSuites(chrome, url, renderer, tests, timeout);
      verifyRenderer(renderer, files);
      stdout.writeln('[$renderer] Verified engine and entrypoint.');
    } finally {
      await chrome.close();
    }
  } finally {
    await server.close(force: true);
  }
}

// Each run gets a fresh Chrome profile and server. Check the actual engine
// and entrypoint served to that browser, even if the loader reported success.
void verifyRenderer(String renderer, Set<String> files) {
  final canvasKit = files.contains('canvaskit.wasm');
  final skwasm = files.contains('skwasm.wasm') || files.contains('skwasm_heavy.wasm');
  final matches = switch (renderer) {
    'canvaskit' => canvasKit && !skwasm && files.contains('main.dart.js'),
    'skwasm' => skwasm && !canvasKit && files.contains('main.dart.wasm'),
    _ => false,
  };
  if (!matches) throw StateError('Expected $renderer, served $files');
}

// Keep one browser connection, but reload the document for each test file.
// This gives each suite its own binding, globals, timers and locale data.
Future<void> _runSuites(Chrome chrome, String url, String renderer, List<String>? tests, Duration timeout) async {
  final tabs = await chrome.chromeConnection.getTabs();
  final page = await tabs.firstWhere((tab) => tab.type == 'page').connect();
  var result = Completer<String>();
  WidgetTestReport? report;
  void finish(String message) {
    if (!result.isCompleted) result.complete(message);
  }

  try {
    page.onClose.listen((_) => finish('Chrome closed before reporting a result'));
    page.onNotification.listen((event) {
      if (event.method == 'Inspector.targetCrashed') finish('Chrome renderer crashed');
    });
    page.runtime.onExceptionThrown.listen((event) {
      final details = event.exceptionDetails;
      finish('Uncaught error: ${details.exception?.description ?? details.text}');
    });
    page.runtime.onConsoleAPICalled.listen((event) {
      final message = event.args.map((arg) => arg.value ?? arg.description).join(' ');
      if (event.type == 'error' || event.type == 'assert') {
        finish('Chrome error: $message');
      } else if (report != null) {
        stdout.writeln('[$renderer] $message');
        final summary = report.add(message);
        if (summary != null) finish(summary);
      } else if (message == releaseSuccess || message.startsWith('FAIL:')) {
        finish(message);
      }
    });
    await page.runtime.enable();
    for (final file in tests ?? const <String?>[null]) {
      result = Completer<String>();
      report = file == null ? null : WidgetTestReport([file]);
      final target = file == null ? url : '$url&suite=${Uri.encodeQueryComponent(file)}';
      final navigation = await page.page.navigate(target);
      final error = navigation.result?['errorText'];
      if (error != null) throw StateError('Chrome could not open $target: $error');
      final summary = await result.future.timeout(
        timeout,
        onTimeout: () => throw TimeoutException('No result from $target', timeout),
      );
      if (!summary.startsWith('PASS:')) throw StateError('$target: $summary');
      stdout.writeln('[$renderer] ${file ?? 'release'} $summary');
    }
  } finally {
    await page.close();
  }
}
