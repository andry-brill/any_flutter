import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('production imports and exports do not depend on a design system', () {
    final designSystem = RegExp(
      r'''(?:import|export)\s+['"]package:(?:material_ui/|cupertino_ui/|flutter/(?:material|cupertino)\.dart|flutter/src/(?:material|cupertino)/)''',
    );
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (file.path.endsWith('.dart')) {
        expect(designSystem.hasMatch(file.readAsStringSync()), isFalse, reason: file.path);
      }
    }
    final dependencies = File('pubspec.yaml')
        .readAsStringSync()
        .split('\ndependencies:')
        .last
        .split('\ndev_dependencies:')
        .first;
    expect(dependencies, isNot(contains('material_ui')));
    expect(dependencies, isNot(contains('cupertino_ui')));
  });

  test('the documented quick start matches the compiled example', () {
    final readme = File('README.md')
        .readAsStringSync()
        .replaceAll('\r\n', '\n')
        .split('## Quick start')
        .last
        .split('```dart\n')[1]
        .split('\n```')
        .first;
    final compiled = File('test/quick_start_test.dart')
        .readAsStringSync()
        .replaceAll('\r\n', '\n')
        .split('// README example begins\n')[1]
        .split('\n// README example ends')[0];
    expect(compiled.trim(), readme.trim());
  });
}
