import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';

const repository = 'https://github.com/andry-brill/any_flutter';
List<String> get webPackages => [
  for (final package in packages)
    if (!package.pure) package.name,
];

// These suites explicitly load fonts and source files from the app bundle.
const assetSuites = {
  'any_treemap': {'example/test/showcase_test.dart'},
};

// Only the native package jobs have a filesystem, isolates and the reference
// rasterizer for our goldens. Keep this list explicit and checked for stale paths.
const nativeSuites = {
  'any_borders': {
    'test/coincident_golden_test.dart',
    'test/corner_gallery_test.dart',
    'test/gallery_golden_test.dart',
    'test/geometry_fixtures_test.dart',
  },
  'any_layout': {'test/grid_golden_test.dart'},
  'any_treemap': {
    'test/golden_test.dart',
    'test/isolate_test.dart',
    'test/layout_strategy_regression_test.dart',
    'test/source_test.dart',
    'example/test/showcase_golden_test.dart',
    'example/test/recipes_golden_test.dart',
  },
};

String get flutterPin => jsonDecode(File('.fvmrc').readAsStringSync())['flutter'] as String;

YamlMap manifest(String directory) => loadYaml(File('$directory/pubspec.yaml').readAsStringSync()) as YamlMap;

class Package {
  Package(this.directory) : name = path.basename(directory), spec = manifest(directory);
  final String directory;
  final String name;
  final YamlMap spec;

  bool get pure => spec['environment']['flutter'] == null;
  String get version => spec['version'] as String;
  String get minimum {
    final constraint = VersionConstraint.parse(spec['environment'][pure ? 'sdk' : 'flutter'] as String);
    if (constraint is! VersionRange || !constraint.includeMin || constraint.min == null) {
      throw StateError('$name needs an inclusive SDK minimum for the consumer check.');
    }
    return constraint.min.toString();
  }

  Iterable<String> get apps =>
      ['example', 'site'].map((app) => '$directory/$app').where((app) => File('$app/pubspec.yaml').existsSync());

  Map<String, String> get matrix => {
    'name': name,
    'sdk': pure ? 'dart' : 'flutter',
    'minimum': minimum,
    'runner': const {'any_treemap', 'any_layout', 'any_borders', 'any_text'}.contains(name)
        ? 'windows-latest'
        : 'ubuntu-latest',
  };
}

List<Package> get packages {
  final entries = Directory('packages')
      .listSync()
      .whereType<Directory>()
      .map((dir) => Package(path.posix.join('packages', path.basename(dir.path))))
      .toList();
  entries.sort((a, b) => a.name.compareTo(b.name));
  return entries;
}

String get flutter => File.fromUri(
  File(Platform.resolvedExecutable).uri.resolve(Platform.isWindows ? '../../../flutter.bat' : '../../../flutter'),
).path;

Future<void> run(String directory, String executable, List<String> args, {bool logArchive = false}) async {
  stdout.writeln('[$directory] ${path.basename(executable)} ${args.join(' ')}');
  final process = await Process.start(
    executable,
    args,
    workingDirectory: directory,
    runInShell: Platform.isWindows && executable.endsWith('.bat'),
    mode: logArchive ? ProcessStartMode.normal : ProcessStartMode.inheritStdio,
  );
  if (logArchive) {
    final error = stderr.addStream(process.stderr);
    final output = await process.stdout.transform(utf8.decoder).join();
    await error;
    stdout.write(output);
    inspectArchive(directory, output);
  }
  final code = await process.exitCode;
  if (code != 0) throw ProcessException(executable, args, 'Check failed in $directory', code);
}

/// Read the tree printed by pub on the pinned SDK, accepting Unicode and ASCII.
Set<String> archiveEntries(String output) {
  final entries = <String>{};
  final parents = <String>[];
  final item = RegExp(r'^((?:[│| ]   )*)(?:[├└]──|[|+\\`]--) (.+?)(?: \([^()]*\))?$');
  for (final line in const LineSplitter().convert(output.split('Total compressed archive size:').first)) {
    final match = item.firstMatch(line);
    if (match == null) continue;
    final depth = match[1]!.length ~/ 4;
    if (depth > parents.length) throw FormatException('Unexpected archive indentation in $line');
    parents.length = depth;
    parents.add(match[2]!);
    entries.add(parents.join('/'));
  }
  return entries;
}

void inspectArchive(String directory, String output) {
  final archive = archiveEntries(output);
  final app = File('$directory/example/pubspec.yaml').existsSync();
  for (final file in [
    'README.md',
    'CHANGELOG.md',
    'LICENSE',
    'pubspec.yaml',
    'lib/${path.basename(directory)}.dart',
    'screenshots/overview.png',
    if (app) ...[
      'example/pubspec.yaml',
      'example/lib/main.dart',
      'example/lib/demo_palette.dart',
      'example/web/index.html',
    ] else
      'example/main.dart',
    if (path.basename(directory) == 'any_layout_engine') 'example/console.dart',
    ...Directory(directory)
        .listSync()
        .map((file) => path.basename(file.path))
        .where((n) => n.startsWith('THIRD_PARTY_LICENSE_')),
    for (final folder in ['assets', 'images'])
      if (Directory('$directory/example/$folder').existsSync())
        for (final file in Directory(
          '$directory/example/$folder',
        ).listSync(recursive: true, followLinks: false).whereType<File>())
          path.posix.joinAll(path.split(path.relative(file.path, from: directory))),
  ]) {
    if (!archive.contains(file)) throw StateError('$directory archive is missing $file');
  }
  const excluded = {
    '.dart_tool',
    'test',
    'site',
    'tool',
    'benchmark',
    'build',
    'coverage',
    'goldens',
    'integration_test',
    'test_driver',
    'pubspec.lock',
    'pubspec_overrides.yaml',
    'AGENTS.md',
    'analysis_options.yaml',
  };
  for (final entry in archive) {
    if (entry.split('/').any(excluded.contains)) throw StateError('Unexpected archive entry in $directory: $entry');
  }
}
