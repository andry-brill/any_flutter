import 'dart:io';

import 'package:pub_semver/pub_semver.dart';
import 'package:test/test.dart';

import '../tool/check.dart' show PackageCheck, changedFiles, packageChecks, withPackageSources;
import '../tool/consumer.dart' show consumerManifest;
import '../tool/screenshots.dart' show installScreenshots;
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

  test('a mismatched release tag fails before validation with a normal CLI failure code', () async {
    final result = await Process.run(
      Platform.resolvedExecutable,
      ['tool/check.dart', 'any_layout', '--release'],
      environment: {'GITHUB_REF': 'refs/tags/any_layout-vinvalid'},
    );
    expect(result.exitCode, 1);
    expect(result.stderr, contains('Release tag does not match'));
    expect(result.stdout, isEmpty);
  });

  test('consumers use only the candidate from the checkout and never override its dependencies', () {
    const flutter = {'sdk': 'flutter'};
    for (final package in packages) {
      final spec = consumerManifest(package.name, package.directory, flutter: !package.pure);
      expect(spec, isNot(contains('dependency_overrides')), reason: package.name);
      expect(spec['dependencies'], {
        package.name: {'path': package.directory},
        if (!package.pure) 'flutter': flutter,
      }, reason: package.name);
      expect(spec['dev_dependencies'], package.pure ? isNull : {'flutter_test': flutter}, reason: package.name);
    }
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
      expect(Directory('$root/packages/any_text').existsSync(), isFalse);
      expect(copy.spec['dependencies']['any_layout_engine'], isA<String>());
      expect(File('$root/pubspec.lock').existsSync(), isFalse);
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

  test('PRs keep every archive job and select native and web checks for owners and consumers', () {
    final libraries = packages;
    void check(List<String>? files, List<String> expected) {
      final matrix = ciMatrix(libraries, files);
      final jobs = matrix['packages']!.cast<Map>();
      expect(jobs.map((job) => job['name']), libraries.map((p) => p.name), reason: '$files');
      expect(
        jobs.where((job) => job['validate']).map((job) => job['name']),
        unorderedEquals(expected),
        reason: '$files',
      );
      expect(matrix['web'], unorderedEquals(expected.where(webPackages.contains)), reason: '$files');
    }

    check(['README.md', 'AGENTS.md'], []);
    check(['packages/any_timeago/README.md'], ['any_timeago']);
    check(['packages/any_layout_engine/lib/engine.dart'], ['any_layout_engine', 'any_layout']);
    check(['packages/any_text/lib/text.dart'], ['any_text', 'any_layout']);
    check(['packages/any_layout/example/lib/main.dart'], ['any_layout']);
    check(
      ['packages/any_sparklines/site/web/index.html', 'packages/any_borders/test/a_test.dart'],
      ['any_borders', 'any_sparklines'],
    );
    final all = libraries.map((p) => p.name).toList();
    check(null, all);
    check([], all);
    for (final file in [
      'tool/check.dart',
      '.github/workflows/ci.yml',
      '.fvmrc',
      'pubspec.lock',
      'packages/any_text/example/pubspec.yaml',
      'packages/any_text/pubspec.yaml',
      'packages/any_text/analysis_options.yaml',
      'packages/removed/lib/old.dart',
      'other.md',
    ]) {
      check(['packages/any_timeago/lib/main.dart', file], all);
    }
  });

  test('dependent selection follows transitive dependencies and terminates on cycles', () {
    final dependencies = {
      'app': {'wrapper'},
      'wrapper': {'library', 'app'},
      'library': <String>{},
      'other': <String>{},
    };
    expect(affectedPackages(['packages/library/lib/main.dart'], dependencies), {'app', 'wrapper', 'library'});
  });

  test('missing or unusable PR bases cannot narrow the matrix', () {
    for (final base in [null, '', 'HEAD', '0' * 40]) {
      expect(changedFiles(base), isNull);
    }
  });

  test('minimum consumer jobs group each library once at its exact declared minimum', () {
    final libraries = packages;
    final jobs = ciMatrix(libraries, null)['minimum']!.cast<Map>();
    expect(jobs.expand((job) => job['packages'] as List), unorderedEquals(libraries.map((p) => p.name)));
    expect(jobs.map((job) => (job['sdk'], job['version'])).toSet(), hasLength(jobs.length));
    for (final package in libraries) {
      final environment = package.spec['environment'];
      final isFlutter = environment['flutter'] != null;
      final constraint = VersionConstraint.parse(environment[isFlutter ? 'flutter' : 'sdk'] as String);
      final job = jobs.singleWhere((job) => job['packages'].contains(package.name));
      final minimum = Version.parse(job['version']);
      expect(job['sdk'], isFlutter ? 'flutter' : 'dart', reason: package.name);
      expect(constraint.allows(minimum), isTrue, reason: package.name);
      expect(constraint.allowsAny(VersionRange(max: minimum)), isFalse, reason: package.name);
    }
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
      for (final package in packages) 'https://pub.dev/packages/${package.name}',
    ]) {
      check(target);
    }
    for (final target in [
      '#other',
      '../IMAGE.png',
      '${rawFiles}missing.png',
      'https://github.com/andry-brill/any_layout',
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

  test('published libraries carry the workspace formatter and use core lints directly', () {
    const directory = 'packages/any_layout_engine';
    const core = 'package:lints/core.yaml';
    const formatter = {'page_width': 120, 'trailing_commas': 'automate'};
    checkAnalysisOptions(directory, {'include': core, 'formatter': formatter});
    for (final options in [
      {'include': '../../analysis_options.yaml', 'formatter': formatter},
      {'include': core},
      {
        'include': core,
        'formatter': {...formatter, 'page_width': 80},
      },
      {
        'include': core,
        'formatter': {...formatter, 'trailing_commas': 'preserve'},
      },
    ]) {
      expect(() => checkAnalysisOptions(directory, options), throwsStateError);
    }
  });

  test('private apps inherit the workspace formatter', () {
    const directory = 'packages/any_layout/example';
    const options = {'include': '../../../analysis_options.yaml'};
    checkAnalysisOptions(directory, options, private: true);
    expect(
      () => checkAnalysisOptions(directory, {
        ...options,
        'formatter': {'page_width': 80},
      }, private: true),
      throwsStateError,
    );
  });

  test('changelogs require release notes for the manifest version and descending history', () {
    const header = '# Changelog\n\n## Unreleased\n\n';
    const current = '## 1.0.0\n\n### Added\n\n- First feature.\n\n';
    void check(String text, {bool release = false}) => checkChangelog('pkg', '1.0.0', text, release: release);
    check('$header${current}## 0.9.0', release: true);
    check('$header$current'.replaceAll('\n', '\r\n'), release: true);
    const pending = '$header- Pending change.\n\n$current';
    check(pending);
    expect(() => check(pending, release: true), throwsStateError);
    expect(() => check('# Changelog\n\n$current'), throwsStateError);
    expect(() => check('${header}## 0.9.0\n\n- Older.'), throwsStateError);
    expect(() => check('${header}## 1.0.0\n\n## 0.9.0\n\n- Older.'), throwsStateError);
    expect(() => check('$header${current}## 1.1.0'), throwsStateError);
    expect(() => check('$header${current}## 1.0.0'), throwsStateError);
  });

  test('Quick starts use the package badge and the correct SDK installation command', () {
    const badge = '[![pub package](https://img.shields.io/pub/v/pkg.svg)](https://pub.dev/packages/pkg)';
    const guide = '$badge\n\n## Quick start\n\n```sh\nflutter pub add pkg\n```\n';
    checkInstallation('pkg', guide, pure: false);
    checkInstallation('pkg', guide.replaceFirst('flutter', 'dart'), pure: true);
    expect(() => checkInstallation('pkg', guide, pure: true), throwsStateError);
    expect(() => checkInstallation('pkg', guide.replaceFirst(badge, ''), pure: false), throwsStateError);
    expect(() => checkInstallation('pkg', guide.replaceFirst('add pkg', 'add other'), pure: false), throwsStateError);
    expect(() => checkInstallation('pkg', guide.replaceFirst('Quick start', 'Example'), pure: false), throwsStateError);
  });

  test('screenshots have a thumbnail first, two overviews and distinct captions', () {
    final images = [
      for (final file in screenshotFiles) {'path': 'screenshots/$file', 'description': 'An example of $file'},
    ];
    checkScreenshots(images, 'pkg');
    for (final invalid in [
      null,
      images.skip(1).toList(),
      images.reversed.toList(),
      [...images, images.last],
      [images.first, images[1], images[1]],
      for (final caption in [null, ' ', 'x' * 161, images.first['description']])
        [
          images.first,
          images[1],
          {...images.last, 'description': caption},
        ],
    ]) {
      expect(() => checkScreenshots(invalid, 'pkg'), throwsStateError);
    }
  });

  test('an incomplete, invalid or oversized capture preserves the previous images', () {
    final temp = Directory.systemTemp.createTempSync('screenshots-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final output = Directory('${temp.path}/output')..createSync();
    final destination = Directory('${temp.path}/screenshots')..createSync();
    for (final file in screenshotFiles) {
      File('${destination.path}/$file').writeAsStringSync('previous');
      File('packages/any_layout/screenshots/$file').copySync('${output.path}/$file');
    }
    final last = File('${output.path}/overview_2.png');
    void checkFailure() {
      expect(() => installScreenshots(output, destination), throwsStateError);
      for (final file in screenshotFiles) {
        expect(File('${destination.path}/$file').readAsStringSync(), 'previous');
      }
    }

    last.deleteSync();
    checkFailure();
    last.writeAsStringSync('invalid');
    checkFailure();
    last.openSync(mode: FileMode.write)
      ..truncateSync(4 * 1024 * 1024)
      ..closeSync();
    checkFailure();
    File('packages/any_layout/screenshots/overview_2.png').copySync(last.path);
    installScreenshots(output, destination);
    for (final file in screenshotFiles) {
      checkPng(File('${destination.path}/$file'));
    }
  });

  test('archives require package analysis options, licenses and samples and reject development files', () {
    const directory = 'packages/any_layout_engine';
    const contents = '''
├── analysis_options.yaml
├── README.md
├── CHANGELOG.md
├── LICENSE
├── THIRD_PARTY_LICENSE_GRID
├── THIRD_PARTY_LICENSE_ROBOTO_MONO
├── THIRD_PARTY_LICENSE_TAFFY
├── pubspec.yaml
├── example
│   ├── console.dart
│   └── main.dart
├── lib
│   └── any_layout_engine.dart
└── screenshots
    ├── screenshot.png
    ├── overview.png
    └── overview_2.png
''';
    inspectArchive(directory, contents);
    expect(archiveEntries('├── example\n│   └── main.dart (1 KB)\n'), contains('example/main.dart'));
    expect(archiveEntries('+-- example\n|   +-- main.dart (1 KB)\n'), contains('example/main.dart'));
    expect(
      () => inspectArchive(directory, contents.replaceFirst('├── LICENSE', '├── LICENSE.extra')),
      throwsStateError,
    );
    for (final file in [
      'analysis_options.yaml',
      'THIRD_PARTY_LICENSE_GRID',
      'THIRD_PARTY_LICENSE_ROBOTO_MONO',
      'main.dart',
      'console.dart',
      ...screenshotFiles,
    ]) {
      expect(() => inspectArchive(directory, contents.replaceFirst(file, '')), throwsStateError);
    }
    for (final file in ['site', 'test', 'pubspec.lock', 'pubspec_overrides.yaml', 'tool']) {
      expect(() => inspectArchive(directory, '$contents└── $file\n'), throwsStateError);
    }
    final nested = contents.replaceFirst('│   ├── console.dart', '│   ├── analysis_options.yaml\n│   ├── console.dart');
    expect(() => inspectArchive(directory, nested), throwsStateError);
  });
}
