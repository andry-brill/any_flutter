// Keep this script dependency-free so older Flutter SDKs can run it directly.
import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> args) async {
  final name = args.first;
  final package = Directory('packages/$name').absolute;
  if (!RegExp(r'^any_[a-z_]+$').hasMatch(name) || !package.existsSync()) {
    throw ArgumentError('Unknown package $name');
  }
  final engine = name == 'any_layout_engine';
  final app = await Directory.systemTemp.createTemp('any_consumer_');
  try {
    final manifest = <String, Object>{
      'name': 'consumer',
      'environment': {'sdk': '>=3.0.0 <4.0.0'},
      'dependencies': {
        name: {'path': package.path},
        if (!engine) 'flutter': {'sdk': 'flutter'},
      },
      if (!engine)
        'dev_dependencies': {
          'flutter_test': {'sdk': 'flutter'},
        },
      if (name == 'any_layout' && !args.contains('--hosted'))
        'dependency_overrides': {
          'any_layout_engine': {'path': Directory('packages/any_layout_engine').absolute.path},
        },
    };
    File('${app.path}/pubspec.yaml').writeAsStringSync(jsonEncode(manifest));
    final readme = File('${package.path}/README.md').readAsStringSync().replaceAll('\r\n', '\n');
    final quickStart = readme.split('## Quick start\n')[1].split('\n## ')[0];
    final sample = quickStart.split('```dart\n')[1].split('\n```')[0];
    if (!sample.contains("import 'package:$name/$name.dart'")) {
      throw StateError('The $name quick start must use the public entry point.');
    }
    if (engine) {
      File('${app.path}/main.dart').writeAsStringSync(sample);
    } else {
      Directory('${app.path}/test').createSync();
      File('${app.path}/test/quick_start.dart').writeAsStringSync(sample);
      File('${app.path}/test/import_test.dart').writeAsStringSync(
        "import 'quick_start.dart' as sample;\n"
        "import 'package:flutter_test/flutter_test.dart';\n"
        "void main() { test('compile the $name quick start', () {}); }\n",
      );
    }
    final tool = engine
        ? Platform.resolvedExecutable
        : File.fromUri(
            File(Platform.resolvedExecutable).uri
                .resolve(Platform.isWindows ? '../../../flutter.bat' : '../../../flutter'),
          ).path;
    for (final command in [
      ['pub', args.contains('--downgrade') ? 'downgrade' : 'get'],
      if (engine) ['run', '--enable-asserts', 'main.dart'] else ['test', '--no-pub', '-r', 'expanded'],
    ]) {
      final result = await Process.start(
        tool,
        command,
        workingDirectory: app.path,
        runInShell: Platform.isWindows,
        mode: ProcessStartMode.inheritStdio,
      );
      exitCode = await result.exitCode;
      if (exitCode != 0) return;
    }
  } finally {
    await app.delete(recursive: true);
  }
}
