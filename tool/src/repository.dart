import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:yaml/yaml.dart';

const repository = 'https://github.com/andry-brill/any_flutter';

String get flutterPin => jsonDecode(File('.fvmrc').readAsStringSync())['flutter'] as String;

YamlMap manifest(String directory) => loadYaml(File('$directory/pubspec.yaml').readAsStringSync()) as YamlMap;

class Package {
  Package(this.directory) : name = path.basename(directory), spec = manifest(directory);
  final String directory;
  final String name;
  final YamlMap spec;

  bool get pure => spec['environment']['flutter'] == null;
  String get version => spec['version'] as String;
  String get minimum => pure ? flutterPin : (spec['environment']['flutter'] as String).replaceFirst('>=', '');

  Iterable<String> get apps =>
      ['example', 'site'].map((app) => '$directory/$app').where((app) => File('$app/pubspec.yaml').existsSync());

  Map<String, String> get matrix => {
    'name': name,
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

void inspectArchive(String directory, String output) {
  final archive = output.split('Total compressed archive size:').first;
  for (final file in [
    'README.md',
    'CHANGELOG.md',
    'LICENSE',
    'pubspec.yaml',
    '${path.basename(directory)}.dart',
    'overview.png',
    'main.dart',
    ...Directory(directory)
        .listSync()
        .map((file) => path.basename(file.path))
        .where((n) => n.startsWith('THIRD_PARTY_LICENSE_')),
  ]) {
    if (!archive.contains(file)) throw StateError('$directory archive is missing $file');
  }
  final forbidden = RegExp(
    r'(?:── |-- )(?:test|site|tool|benchmark|build|coverage|goldens|pubspec\.lock|pubspec_overrides\.yaml|AGENTS\.md|analysis_options\.yaml)(?:\s|$)',
    multiLine: true,
  );
  final match = forbidden.firstMatch(archive);
  if (match != null) throw StateError('Unexpected archive entry in $directory: ${match[0]}');
}
