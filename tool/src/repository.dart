import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as path;
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';

const repository = 'https://github.com/andry-brill/any_flutter';
const screenshotFiles = ['screenshot.png', 'overview.png', 'overview_2.png'];

void checkPng(File file) {
  if (!file.existsSync() || file.lengthSync() >= 4 * 1024 * 1024) {
    throw StateError('Missing or oversized screenshot: ${file.path}');
  }
  final input = file.openSync();
  try {
    final header = ByteData.sublistView(input.readSync(24));
    if (header.lengthInBytes != 24 ||
        header.getUint32(0) != 0x89504e47 ||
        header.getUint32(4) != 0x0d0a1a0a ||
        header.getUint32(12) != 0x49484452 ||
        header.getUint32(16) != 1200 ||
        header.getUint32(20) != 1200) {
      throw StateError('Expected a 1200 × 1200 PNG: ${file.path}');
    }
  } finally {
    input.closeSync();
  }
}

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

  String get runner => const {'any_treemap', 'any_layout', 'any_borders', 'any_text'}.contains(name)
      ? 'windows-latest'
      : 'ubuntu-latest';

  Set<String> get dependencies => {
    for (final owner in [spec, ...apps.map(manifest)])
      for (final section in ['dependencies', 'dev_dependencies']) ...?(owner[section] as Map?)?.keys.cast<String>(),
  };
}

/// Only narrow PRs with known owners. A manifest change can also remove an
/// edge from the graph, so the current manifests alone would be insufficient.
Set<String> affectedPackages(List<String>? changes, Map<String, Set<String>> dependencies) {
  final all = dependencies.keys.toSet();
  if (changes == null || changes.isEmpty) return all;
  final affected = <String>{};
  for (final file in changes) {
    if (file == 'README.md' || file == 'AGENTS.md') continue;
    final parts = file.split('/');
    if (parts.length < 3 || parts.first != 'packages' || !all.contains(parts[1])) return all;
    if (const {
      'pubspec.yaml',
      'pubspec.lock',
      'pubspec_overrides.yaml',
      'analysis_options.yaml',
    }.contains(parts.last)) {
      return all;
    }
    affected.add(parts[1]);
  }
  // Follow reverse dependencies transitively, including imports from apps.
  var previousSize = -1;
  while (previousSize != affected.length) {
    previousSize = affected.length;
    for (final entry in dependencies.entries) {
      if (entry.value.any(affected.contains)) affected.add(entry.key);
    }
  }
  return affected;
}

Map<String, List<Object>> ciMatrix(List<Package> libraries, List<String>? changes) {
  final affected = affectedPackages(changes, {for (final p in libraries) p.name: p.dependencies});
  final groups = <(String, String), List<String>>{};
  for (final p in libraries) {
    final key = (p.pure ? 'dart' : 'flutter', p.minimum);
    (groups[key] ??= []).add(p.name);
  }
  return {
    // Every package still runs archive and Git diff checks.
    'packages': [
      for (final p in libraries) {'name': p.name, 'runner': p.runner, 'validate': affected.contains(p.name)},
    ],
    'web': [
      for (final p in libraries)
        if (!p.pure && affected.contains(p.name)) p.name,
    ],
    'minimum': [
      for (final entry in groups.entries) {'sdk': entry.key.$1, 'version': entry.key.$2, 'packages': entry.value},
    ],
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
    'analysis_options.yaml',
    'lib/${path.basename(directory)}.dart',
    for (final name in screenshotFiles) 'screenshots/$name',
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
  };
  for (final entry in archive) {
    if (entry.endsWith('/analysis_options.yaml') || entry.split('/').any(excluded.contains)) {
      throw StateError('Unexpected archive entry in $directory: $entry');
    }
  }
}
