import 'dart:io';

import 'package:pub_semver/pub_semver.dart';
import 'package:test/test.dart';

import '../tool/check.dart' show PackageCheck, packageChecks, withPackageSources;
import '../tool/src/catalogue.dart';
import '../tool/src/links.dart';
import '../tool/src/metadata.dart';
import '../tool/src/repository.dart';

void main() {
  test('development, compatibility, archive and release commands are mutually exclusive', () {
    final names = packages.map((p) => p.name);
    final all = packageChecks(['--all'])!;
    expect(all.mode, PackageCheck.development);
    expect(all.selected.map((p) => p.name), names);
    final archives = packageChecks(['--archives'])!;
    expect(archives.mode, PackageCheck.archives);
    expect(archives.selected.map((p) => p.name), names);
    expect(packageChecks(['--all', '--upgrade'])!.mode, PackageCheck.upgrade);
    for (final mode in PackageCheck.values) {
      final checks = packageChecks(['any_text', if (mode != PackageCheck.development) '--${mode.name}'])!;
      expect(checks.mode, mode);
      expect(checks.selected.single.name, 'any_text');
    }
    expect(packageChecks(['unknown']), isNull);
    expect(packageChecks(['any_text', '--archive']), isNull);
    expect(packageChecks(['--all', '--upgrade', '--release']), isNull);
    expect(packageChecks(['any_text', '--archives', '--upgrade']), isNull);
  });

  test('an upgrade resolves a focused workspace without changing the checkout or its lock', () async {
    final layout = Package('packages/any_layout');
    final original = File('pubspec.lock');
    final contents = original.readAsBytesSync();
    late Directory scratch;
    await withPackageSources(layout, (root, copy) async {
      scratch = Directory(root);
      expect(Directory('$root/.git').existsSync(), isFalse);
      expect(Directory('${copy.directory}/.dart_tool').existsSync(), isFalse);
      expect(Directory('${copy.directory}/example/build').existsSync(), isFalse);
      expect(File('${copy.directory}/pubspec.lock').existsSync(), isFalse);
      expect(copy.apps.single, '${copy.directory}/example');
      final spec = manifest(root);
      expect(
        spec['workspace'],
        unorderedEquals([
          'packages/any_layout',
          'packages/any_layout/example',
          'packages/any_layout_engine',
          'packages/any_text',
          'packages/any_text/example',
        ]),
      );
      expect(spec['dependencies'], isNull);
      expect(spec['dev_dependencies'], isNull);
      for (final file in [
        'analysis_options.yaml',
        'tool/consumer.dart',
        'packages/any_layout_engine/lib/any_layout_engine.dart',
        'packages/any_text/lib/any_text.dart',
        '${layout.directory}/lib/any_layout.dart',
        '${layout.directory}/pubspec.yaml',
        '${layout.directory}/example/pubspec.yaml',
        '${layout.directory}/example/test/release.dart',
      ]) {
        expect(File('$root/$file').readAsBytesSync(), File(file).readAsBytesSync(), reason: file);
      }
      final lock = File('$root/pubspec.lock');
      expect(lock.existsSync(), isFalse);
      lock.writeAsStringSync('changed by upgrade');
      expect(original.readAsBytesSync(), contents);
    });
    expect(scratch.existsSync(), isFalse);
    expect(original.readAsBytesSync(), contents);
  });

  test('isolated checks propagate errors and remove temporary files on failure', () async {
    late Directory scratch;
    final failure = StateError('failed validation');
    await expectLater(
      withPackageSources(Package('packages/any_layout'), (root, copy) async {
        scratch = Directory(root);
        File('$root/pubspec.lock').writeAsStringSync('temporary');
        throw failure;
      }),
      throwsA(same(failure)),
    );
    expect(scratch.existsSync(), isFalse);
  });

  test('hosted Layout validation resolves the library alone without the engine or overrides', () async {
    await withPackageSources(Package('packages/any_layout'), (root, copy) async {
      expect(manifest(root)['workspace'], ['packages/any_layout']);
      expect(Directory('$root/packages/any_layout_engine').existsSync(), isFalse);
      expect(File('${copy.directory}/pubspec_overrides.yaml').existsSync(), isFalse);
      expect(File('${copy.apps.single}/pubspec_overrides.yaml').existsSync(), isFalse);
      expect(File('${copy.directory}/lib/any_layout.dart').existsSync(), isTrue);
    }, hosted: true);
  });

  test('a Dart-only upgrade excludes Flutter and the site joins its parent upgrade', () async {
    await withPackageSources(Package('packages/any_layout_engine'), (root, copy) async {
      expect(manifest(root)['workspace'], ['packages/any_layout_engine']);
      expect(manifest(root)['environment']['flutter'], isNull);
    });
    await withPackageSources(Package('packages/any_sparklines'), (root, copy) async {
      expect(manifest(root)['workspace'], [
        'packages/any_sparklines',
        'packages/any_sparklines/example',
        'packages/any_sparklines/site',
      ]);
    });
  });

  test('minimum consumer jobs use the declared SDK independently of the development pin', () {
    for (final package in packages) {
      final environment = package.spec['environment'];
      final isFlutter = environment['flutter'] != null;
      final constraint = VersionConstraint.parse(environment[isFlutter ? 'flutter' : 'sdk'] as String);
      final job = package.matrix;
      final minimum = Version.parse(job['minimum']!);
      expect(job['sdk'], isFlutter ? 'flutter' : 'dart', reason: package.name);
      expect(constraint.allows(minimum), isTrue, reason: package.name);
      expect(constraint.allowsAny(VersionRange(max: minimum)), isFalse, reason: package.name);
    }
  });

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

  test('every manifest belongs to the workspace with one root lock and no committed overrides', () {
    const files = {'pubspec.yaml', 'pubspec.lock', 'example/pubspec.yaml'};
    const workspace = ['.', 'example'];
    checkTrackedFiles(files, workspace);
    expect(() => checkTrackedFiles(files, ['.']), throwsStateError);
    expect(() => checkTrackedFiles(files, [...workspace, 'site']), throwsStateError);
    expect(() => checkTrackedFiles({...files}..remove('pubspec.lock'), workspace), throwsStateError);
    for (final file in [
      'library/pubspec.lock',
      'example/pubspec.lock',
      'tool/screenshots/pubspec.lock',
      'pubspec_overrides.yaml',
      'test/pubspec_overrides.yaml',
      'lib/.github/workflows/ci.yml',
    ]) {
      expect(() => checkTrackedFiles({...files, file}, workspace), throwsStateError, reason: file);
    }
  });

  test('library SDK constraints stay aligned and the engine stays independent of Flutter', () {
    const dart = {'sdk': '>=3.13.7 <4.0.0'};
    const flutter = {...dart, 'flutter': '>=3.47.9'};
    checkLibrarySdk('engine', dart, flutter: false);
    checkLibrarySdk('app', flutter, flutter: true);
    expect(() => checkLibrarySdk('engine', flutter, flutter: false), throwsStateError);
    expect(() => checkLibrarySdk('app', dart, flutter: true), throwsStateError);
    expect(() => checkLibrarySdk('app', {...flutter, 'flutter': '>=3.47.0'}, flutter: true), throwsStateError);
    expect(() => checkLibrarySdk('app', {...flutter, 'sdk': '^3.13.0'}, flutter: true), throwsStateError);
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
│   ├── console.dart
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
    for (final file in ['THIRD_PARTY_LICENSE_GRID', 'main.dart', 'console.dart', 'overview.png']) {
      expect(() => inspectArchive(directory, contents.replaceFirst(file, '')), throwsStateError);
    }
    for (final file in ['site', 'test', 'pubspec.lock', 'pubspec_overrides.yaml', 'tool']) {
      expect(() => inspectArchive(directory, '$contents└── $file\n'), throwsStateError);
    }
  });
}
