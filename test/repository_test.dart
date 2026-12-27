import 'package:test/test.dart';

import '../tool/src/catalogue.dart';
import '../tool/src/links.dart';
import '../tool/src/metadata.dart';
import '../tool/src/repository.dart';

void main() {
  test('the catalogue can be refreshed without changing the surrounding text', () {
    final sample = 'Before\n$start\nold\n$end\nAfter';
    final updated = updateCatalogue(sample, packages);
    expect(updated, startsWith('Before\n$start'));
    expect(updated, endsWith('$end\nAfter'));
    expect(updateCatalogue(updated, packages), updated);
    for (final p in packages) {
      expect(updated, contains('${p.directory}/screenshots/overview.png'));
    }
    expect(() => updateCatalogue('No markers', packages), throwsFormatException);
    expect(() => updateCatalogue(sample, packages.sublist(1)), throwsStateError);
  });

  test('local, raw, GitHub and heading links resolve against versioned files', () {
    const files = {'doc/example.md', 'image.png', 'README.md'};
    void check(String url) =>
        checkLinks({'doc/example.md': '## Local heading\n\n[See]($url)', 'README.md': '## API (Dart)'}, files);
    for (final target in [
      '#local-heading',
      '../image.png',
      '${rawFiles}image.png',
      '$repository/blob/main/README.md#api-dart',
    ]) {
      check(target);
    }
    for (final target in [
      '#other',
      '../IMAGE.png',
      '${rawFiles}missing.png',
      'https://pub.dev/packages/any_layout_engine',
    ]) {
      expect(() => check(target), throwsStateError, reason: target);
    }
  });

  test('only private applications and the two tool projects track lockfiles', () {
    const files = {'pubspec.lock', 'tool/screenshots/pubspec.lock', 'example/pubspec.lock'};
    checkTrackedFiles(files, ['example']);
    expect(() => checkTrackedFiles(files, ['example', 'site']), throwsStateError);
    for (final file in ['library/pubspec.lock', 'test/pubspec_overrides.yaml', 'lib/.github/workflows/ci.yml']) {
      expect(() => checkTrackedFiles({...files, file}, ['example']), throwsStateError);
    }
  });

  test('changelog checks the manifest version and descending history', () {
    void check(String headings) => checkChangelog('pkg', '1.0.0', '# Changelog\n\n$headings');
    check('## Unreleased\n\n## 1.0.0\n\n## 0.9.0');
    expect(() => check('## 0.9.0'), throwsStateError);
    expect(() => check('## 1.0.0\n\n## 1.1.0'), throwsStateError);
    expect(() => check('## 1.0.0\n\n## 1.0.0'), throwsStateError);
  });

  test('archive checks require licenses and samples and reject development files', () {
    const directory = 'packages/any_layout_engine';
    const contents = '''
├── README.md
├── CHANGELOG.md
├── LICENSE
├── THIRD_PARTY_LICENSE_GRID
├── THIRD_PARTY_LICENSE_TAFFY
├── pubspec.yaml
├── example
│   └── main.dart
├── lib
│   └── any_layout_engine.dart
└── screenshots
    └── overview.png
''';
    inspectArchive(directory, contents);
    expect(archiveEntries('├── example\n│   └── main.dart (1 KB)\n'), contains('example/main.dart'));
    expect(archiveEntries('+-- example\n|   +-- main.dart (1 KB)\n'), contains('example/main.dart'));
    expect(
      () => inspectArchive(directory, contents.replaceFirst('├── LICENSE', '├── LICENSE.extra')),
      throwsStateError,
    );
    for (final file in ['THIRD_PARTY_LICENSE_GRID', 'main.dart', 'overview.png']) {
      expect(() => inspectArchive(directory, contents.replaceFirst(file, '')), throwsStateError);
    }
    for (final file in ['site', 'test', 'pubspec.lock', 'pubspec_overrides.yaml', 'tool']) {
      expect(() => inspectArchive(directory, '$contents└── $file\n'), throwsStateError);
    }
  });
}
