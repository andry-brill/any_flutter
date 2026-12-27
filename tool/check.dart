import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;

import 'src/metadata.dart';
import 'src/repository.dart';

final dart = Platform.resolvedExecutable;

enum PackageCheck { development, upgrade, archives, release }

({List<Package> selected, PackageCheck mode})? packageChecks(List<String> args) {
  final selection = switch (args) {
    ['--archives'] => ('--all', PackageCheck.archives),
    [final name] => (name, PackageCheck.development),
    [final name, '--upgrade'] => (name, PackageCheck.upgrade),
    [final name, '--archives'] => (name, PackageCheck.archives),
    [final name, '--release'] => (name, PackageCheck.release),
    _ => null,
  };
  if (selection == null) return null;
  final (name, mode) = selection;
  final selected = packages.where((p) => name == '--all' || name == p.name).toList();
  return selected.isEmpty ? null : (selected: selected, mode: mode);
}

/// Compare the tested merge tree to its base. Disable rename detection so
/// both owners of a moved file are selected, including the deleted path.
List<String>? changedFiles(String? base) {
  if (base == null || !RegExp(r'^[0-9a-f]{40}$').hasMatch(base)) return null;
  try {
    final args = ['diff', '--no-renames', '--name-only', '-z', base, 'HEAD', '--'];
    final diff = Process.runSync('git', args, stdoutEncoding: utf8);
    if (diff.exitCode == 0) return (diff.stdout as String).split('\x00').where((file) => file.isNotEmpty).toList();
  } on ProcessException catch (error) {
    stderr.writeln(error);
  } on FormatException catch (error) {
    stderr.writeln(error);
  }
  return null;
}

Future<void> main(List<String> args) async {
  // The Windows Pub launcher treats an unhandled Dart error (255) as an
  // outdated snapshot and can retry the entire command through FVM.
  try {
    await _runChecks(args);
  } catch (error, stack) {
    stderr.writeln('$error\n$stack');
    exitCode = 1;
  }
}

Future<void> _runChecks(List<String> args) async {
  if (args.length == 1 && args.single == '--matrix') {
    final base = Platform.environment['CI_PR_BASE'];
    final changes = changedFiles(base);
    if (base != null && base.isNotEmpty && changes == null) {
      stderr.writeln('Cannot determine the PR changes. Running full CI.');
    }
    final matrix = ciMatrix(packages, changes);
    for (final entry in matrix.entries) {
      print('${entry.key}=${jsonEncode(entry.value)}');
    }
    return;
  }
  if (args.isEmpty) {
    await format('.');
    await run('.', dart, ['analyze', 'tool']);
    await run('.', dart, ['analyze', 'test']);
    await run('.', dart, ['test', '-r', 'expanded']);
    checkMetadata();
    return;
  }
  final checks = packageChecks(args);
  if (checks == null) {
    stderr.writeln(
      'Usage: dart run tool/check.dart [--matrix|--archives|<name|--all> [--upgrade|--archives|--release]]',
    );
    exitCode = 64;
    return;
  }
  for (final p in checks.selected) {
    switch (checks.mode) {
      case PackageCheck.archives:
        await checkArchive(p.directory, p.pure ? dart : flutter);
      case PackageCheck.upgrade:
        await withPackageSources(p, (root, copy) => validate(copy, root: root, upgrade: true));
      case PackageCheck.release:
        await checkReleaseVersion(p);
        await validate(p, release: true);
        await checkArchive(p.directory, p.pure ? dart : flutter);
        if (p.name == 'any_layout') await checkHostedLayout(p);
      case PackageCheck.development:
        await validate(p);
    }
  }
}

Future<void> format(String owner) async {
  final git = await Process.run(
    'git',
    ['ls-files', '-z', '--', '*.dart'],
    workingDirectory: owner,
    stdoutEncoding: utf8,
  );
  if (git.exitCode != 0) throw StateError(git.stderr.toString());
  final files = (git.stdout as String).split('\x00').where((f) {
    if (f.isEmpty || !File('$owner/$f').existsSync()) return false;
    if (owner == '.' && f.startsWith('packages/')) return false;
    if (f == 'test/fixtures/taffy/fixtures.g.dart') return false;
    return !['example', 'site'].any((d) => f.startsWith('$d/') && File('$owner/$d/pubspec.yaml').existsSync());
  }).toList();
  if (files.isNotEmpty) await run(owner, dart, ['format', '--output=none', '--set-exit-if-changed', ...files]);
}

Future<void> validate(Package p, {String root = '.', bool upgrade = false, bool release = false}) async {
  final dir = p.directory;
  final sdk = p.pure ? dart : flutter;
  if (upgrade) {
    await run(root, sdk, ['pub', 'upgrade']);
  } else {
    await format(dir);
  }
  await run(dir, sdk, ['analyze', if (!p.pure) '--no-pub']);
  await run(dir, sdk, ['test', if (!p.pure) '--no-pub', '-r', 'expanded']);
  if (p.name == 'any_layout_engine') {
    await run(dir, dart, ['run', 'tool/import_taffy.dart', '--verify']);
    await run(dir, dart, ['run', '--enable-asserts', 'example/main.dart']);
  }
  if (p.pure || p.name == 'any_treemap') {
    final exe = Platform.isWindows ? 'core-smoke.exe' : 'core-smoke';
    Directory('$dir/build').createSync();
    await run(dir, dart, ['run', 'tool/core_smoke.dart']);
    await run(dir, dart, ['compile', 'exe', 'tool/core_smoke.dart', '-o', 'build/$exe']);
    await run(dir, path.absolute('$dir/build/$exe'), []);
  }
  if (p.name == 'any_treemap') {
    await run(dir, dart, ['run', 'benchmark/layout_benchmark.dart', '--verify']);
  }
  // Use the repository's locked dartdoc for consistent SDK import handling.
  if (!upgrade) {
    await run('.', dart, [
      'run',
      'dartdoc',
      '--input',
      dir,
      '--output',
      '$dir/doc/api',
      '--errors=unresolved-doc-reference',
    ]);
  }
  for (final app in p.apps) {
    if (!upgrade) await format(app);
    await run(app, flutter, ['analyze', '--no-pub']);
    if (Directory('$app/test').existsSync()) await run(app, flutter, ['test', '--no-pub', '-r', 'expanded']);
    await run(app, flutter, ['build', 'web', '--no-pub']);
  }
  await run(root, dart, ['tool/consumer.dart', p.name, if (upgrade) '--downgrade', if (release) '--hosted']);
}

Future<void> checkArchive(String directory, String sdk) =>
    run(directory, sdk, ['pub', 'publish', '--dry-run'], logArchive: true);

/// Build a disposable workspace from current sources. Keep unrelated packages
/// and root tooling out of the upgrade, and resolve hosted releases without
/// the local engine or any example dependencies.
Future<void> withPackageSources(
  Package package,
  Future<void> Function(String root, Package copy) check, {
  bool hosted = false,
}) async {
  final libraries = [
    package,
    if (!hosted && package.name == 'any_layout') ...[
      Package('packages/any_layout_engine'),
      Package('packages/any_text'),
    ],
  ];
  final files = await Process.run('git', [
    'ls-files',
    '-z',
    '--cached',
    if (!hosted) ...['--others', '--exclude-standard'],
    '--',
    'analysis_options.yaml',
    'tool/consumer.dart',
    for (final library in libraries) library.directory,
  ], stdoutEncoding: utf8);
  if (files.exitCode != 0) throw StateError(files.stderr.toString());
  final temp = await Directory.systemTemp.createTemp(hosted ? 'any_release_' : 'any_upgrade_');
  try {
    await File('${temp.path}/pubspec.yaml').writeAsString(
      jsonEncode({
        'name': 'any_flutter_validation',
        'publish_to': 'none',
        'environment': {'sdk': manifest('.')['environment']['sdk']},
        'workspace': [
          for (final library in libraries) ...[library.directory, if (!hosted) ...library.apps],
        ],
      }),
    );
    for (final file in (files.stdout as String).split('\x00')) {
      if (file.isEmpty || file.endsWith('/pubspec_overrides.yaml')) continue;
      if (!hosted && FileSystemEntity.typeSync(file, followLinks: false) == FileSystemEntityType.notFound) continue;
      final target = File('${temp.path}/$file');
      await target.parent.create(recursive: true);
      await File(file).copy(target.path);
    }
    final copy = Package('${temp.path}/${package.directory}');
    try {
      await check(temp.path, copy);
    } catch (_) {
      await _saveGoldenDiffs(copy);
      rethrow;
    }
  } finally {
    await temp.delete(recursive: true);
  }
}

Future<void> _saveGoldenDiffs(Package package) async {
  Directory? output;
  for (final owner in [package.directory, ...package.apps]) {
    final failures = Directory('$owner/test/failures');
    if (!failures.existsSync()) continue;
    for (final file in failures.listSync(recursive: true, followLinks: false).whereType<File>()) {
      if (output == null) {
        final parent = await Directory('build/validation-failures').create(recursive: true);
        output = await parent.createTemp('${package.name}-');
      }
      final target = File(path.join(output.path, path.relative(file.path, from: package.directory)));
      await target.parent.create(recursive: true);
      await file.copy(target.path);
    }
  }
  if (output != null) stderr.writeln('Saved golden differences in ${output.path}');
}

Future<void> checkReleaseVersion(Package p) async {
  final tag = Platform.environment['GITHUB_REF'];
  if (tag != null && tag.startsWith('refs/tags/') && tag != 'refs/tags/${p.name}-v${p.version}') {
    throw StateError('Release tag does not match the package version.');
  }
  checkChangelog(p.name, p.version, File('${p.directory}/CHANGELOG.md').readAsStringSync(), release: true);
  final client = HttpClient();
  try {
    final url = Uri.https('pub.dev', '/api/packages/${p.name}/versions/${p.version}');
    final response = await (await client.getUrl(url)).close();
    await response.drain<void>();
    if (response.statusCode == 200) throw StateError('${p.name} ${p.version} is already published.');
    if (response.statusCode != 404) throw HttpException('Could not verify version availability', uri: url);
  } finally {
    client.close();
  }
}

// The workspace normally satisfies Layout's hosted constraint locally.
Future<void> checkHostedLayout(Package p) => withPackageSources(p, (_, copy) async {
  await run(copy.directory, flutter, ['pub', 'get', '--no-example']);
  await run(copy.directory, flutter, ['test', '--no-pub', '-r', 'expanded']);
  await checkArchive(copy.directory, flutter);
}, hosted: true);
