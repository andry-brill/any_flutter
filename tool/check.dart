import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;

import 'src/metadata.dart';
import 'src/repository.dart';

final dart = Platform.resolvedExecutable;

Future<void> main(List<String> args) async {
  if (args.contains('--matrix')) {
    print('packages=${jsonEncode(packages.map((p) => p.matrix).toList())}');
    return;
  }
  if (args.length == 1 && args.single == '--archives') {
    for (final p in packages) {
      await checkArchive(p.directory, p.pure ? dart : flutter);
    }
    return;
  }
  if (args.isEmpty) {
    await format('.');
    await run('.', dart, ['analyze', 'tool']);
    await run('.', dart, ['analyze', 'test']);
    await run('.', dart, ['test', '-r', 'expanded']);
    checkMetadata();
    await run('.', dart, ['run', 'tool/palette.dart', '--check']);
    await run('.', dart, ['run', 'tool/update_readme.dart', '--check']);
    return;
  }
  final selected = args.first == '--all' ? packages : [packages.singleWhere((p) => p.name == args.first)];
  for (final p in selected) {
    await validate(p, upgrade: args.contains('--upgrade'), release: args.contains('--release'));
  }
}

Future<void> format(String owner) async {
  final git = await Process.run('git', ['ls-files', '--', '*.dart'], workingDirectory: owner);
  if (git.exitCode != 0) throw StateError(git.stderr.toString());
  final files = const LineSplitter().convert(git.stdout as String).where((f) {
    if (owner == '.' && (f.startsWith('packages/') || f.startsWith('tool/screenshots/'))) return false;
    if (f == 'test/fixtures/taffy/fixtures.g.dart') return false;
    return !['example', 'site'].any((d) => f.startsWith('$d/') && File('$owner/$d/pubspec.yaml').existsSync());
  }).toList();
  if (files.isNotEmpty) await run(owner, dart, ['format', '--output=none', '--set-exit-if-changed', ...files]);
}

Future<void> validate(Package p, {required bool upgrade, required bool release}) async {
  final dir = p.directory;
  final sdk = p.pure ? dart : flutter;
  final get = upgrade ? 'upgrade' : 'get';
  await run(dir, sdk, ['pub', get, if (!p.pure) '--no-example']);
  if (!upgrade) await format(dir);
  await run(dir, sdk, ['analyze', if (!p.pure) '--no-pub']);
  await run(dir, sdk, ['test', if (!p.pure) '--no-pub', '-r', 'expanded']);
  if (p.name == 'any_layout_engine') {
    await run(dir, dart, ['run', 'tool/import_taffy.dart', '--verify']);
    await run(dir, dart, ['run', '--enable-asserts', 'example/main.dart']);
  }
  if (p.name == 'any_treemap') {
    final exe = Platform.isWindows ? 'core-smoke.exe' : 'core-smoke';
    Directory('$dir/build').createSync();
    await run(dir, dart, ['run', 'tool/core_smoke.dart']);
    await run(dir, dart, ['compile', 'exe', 'tool/core_smoke.dart', '-o', 'build/$exe']);
    await run(dir, path.absolute('$dir/build/$exe'), []);
    await run(dir, dart, ['run', 'benchmark/layout_benchmark.dart', '--verify']);
  }
  // The bundled dartdoc in Flutter 3.47.9 crashes while parsing SDK doc imports.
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
    await run(app, flutter, ['pub', get, if (!upgrade) '--enforce-lockfile']);
    if (!upgrade) await format(app);
    await run(app, flutter, ['analyze', '--no-pub']);
    if (Directory('$app/test').existsSync()) await run(app, flutter, ['test', '--no-pub', '-r', 'expanded']);
    await run(app, flutter, ['build', 'web', '--no-pub']);
  }
  await run('.', dart, ['tool/consumer.dart', p.name, if (upgrade) '--downgrade', if (release) '--hosted']);
  if (!upgrade) await checkArchive(dir, sdk);
  if (release) await checkRelease(p);
}

Future<void> checkArchive(String directory, String sdk) =>
    run(directory, sdk, ['pub', 'publish', '--dry-run'], logArchive: true);

Future<void> checkRelease(Package p) async {
  final tag = Platform.environment['GITHUB_REF'];
  if (tag != null && tag.startsWith('refs/tags/') && tag != 'refs/tags/${p.name}-v${p.version}') {
    throw StateError('Release tag does not match the package version.');
  }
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
  // Only the two known local engine overrides may be present in development.
  if (p.name == 'any_layout') {
    final temp = await Directory.systemTemp.createTemp('any_release_');
    try {
      final paths = await Process.run('git', ['ls-files', '--', p.directory]);
      if (paths.exitCode != 0) throw StateError(paths.stderr.toString());
      for (final file in const LineSplitter().convert(paths.stdout as String)) {
        if (file.endsWith('/pubspec_overrides.yaml')) continue;
        final target = File('${temp.path}/$file');
        await target.parent.create(recursive: true);
        await File(file).copy(target.path);
      }
      await File('analysis_options.yaml').copy('${temp.path}/analysis_options.yaml');
      final clean = '${temp.path}/${p.directory}';
      await run(clean, flutter, ['pub', 'get', '--no-example']);
      await run(clean, flutter, ['test', '--no-pub', '-r', 'expanded']);
      await checkArchive(clean, flutter);
    } finally {
      await temp.delete(recursive: true);
    }
  }
}
