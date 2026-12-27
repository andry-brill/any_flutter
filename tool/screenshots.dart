import 'dart:io';

import 'package:path/path.dart' as path;

import 'src/repository.dart';

Future<void> main(List<String> args) async {
  final selected = args.length == 1
      ? packages.where((p) => args.single == '--all' || args.single == p.name)
      : <Package>[];
  if (selected.isEmpty) {
    stderr.writeln('Usage: dart run tool/screenshots.dart <package|--all>');
    exitCode = 64;
    return;
  }
  for (final package in selected) {
    try {
      await generate(package);
    } catch (error, stack) {
      stderr.writeln('${package.name}: $error\n$stack');
      exitCode = 1;
    }
  }
}

Future<void> generate(Package package) async {
  final build = await Directory('build').create();
  final output = await build.createTemp('${package.name}-');
  try {
    if (package.pure) {
      await _render('.', 'tool/src/terminal.dart', output);
    } else {
      for (final app in package.apps) {
        await _render(app, '$app/tool/screenshots.dart', output);
      }
    }
    installScreenshots(output, Directory('${package.directory}/screenshots'));
    stdout.writeln('Rendered ${package.name} (${screenshotFiles.length} images).');
  } finally {
    await output.delete(recursive: true);
  }
}

// Run inside each app for its asset bundle. Connect the app to repository
// tooling only during capture, so examples still analyze in isolation.
Future<void> _render(String app, String scenes, Directory output) async {
  final target = File('$app/build/capture_screenshots.dart')..createSync(recursive: true, exclusive: true);
  String relative(String file) => path.split(path.relative(file, from: target.parent.path)).join('/');
  try {
    target.writeAsStringSync('''
import '${relative('tool/src/capture.dart')}';
import '${relative(scenes)}';

void main() => capture(screenshots);
''');
    await run(app, flutter, [
      'test',
      '--no-pub',
      '-r',
      'expanded',
      '--dart-define=SCREENSHOT_ROOT=${Directory.current.path}',
      '--dart-define=SCREENSHOT_OUTPUT=${output.absolute.path}',
      if (app == '.') '--dart-define=DART_BIN=${path.dirname(Platform.resolvedExecutable)}',
      'build/capture_screenshots.dart',
    ]);
  } finally {
    target.deleteSync();
  }
}

void installScreenshots(Directory output, Directory destination) {
  final names = output.listSync().map((f) => path.basename(f.path)).toSet();
  if (names.length != screenshotFiles.length || !names.containsAll(screenshotFiles)) {
    throw StateError('Expected $screenshotFiles, received $names.');
  }
  for (final name in screenshotFiles) {
    checkPng(File('${output.path}/$name'));
  }
  destination.createSync(recursive: true);
  for (final name in screenshotFiles) {
    File('${output.path}/$name').renameSync('${destination.path}/$name');
  }
}
