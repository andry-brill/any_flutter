import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';

import 'links.dart';
import 'repository.dart';

String _read(String file) => File(file).readAsStringSync().replaceAll('\r\n', '\n');

void require(bool condition, String problem) {
  if (!condition) throw StateError(problem);
}

void checkChangelog(String name, String version, String contents, {bool release = false}) {
  final sections = contents.replaceAll('\r\n', '\n').split(RegExp(r'^## ', multiLine: true));
  require(
    sections.length >= 3 && sections.first.trim() == '# Changelog' && sections[1].startsWith('Unreleased\n'),
    '$name needs a changelog starting with ## Unreleased.',
  );
  if (release) {
    require(sections[1].trim() == 'Unreleased', 'Move pending $name changes into $version before release.');
  }
  final titles = sections.skip(2).map((section) => section.split('\n').first);
  require(titles.first == version, '$name needs a changelog entry for $version after Unreleased.');
  require(sections[2].contains('\n- '), 'Describe the changes in $name $version.');
  final versions = titles.map(Version.parse).toList();
  for (var i = 1; i < versions.length; i++) {
    require(versions[i] < versions[i - 1], '$name changelog versions must be unique and newest first.');
  }
}

void checkInstallation(String name, String readme, {required bool pure}) {
  final command = '${pure ? 'dart' : 'flutter'} pub add $name';
  final sections = readme.split('## Quick start\n');
  final quickStart = sections.length == 2 ? sections.last.split('\n## ').first : '';
  require(quickStart.split('\n').contains(command), 'Include "$command" in the $name Quick start.');
  require(
    readme.contains('(https://img.shields.io/pub/v/$name.svg)](https://pub.dev/packages/$name)'),
    'Link the $name pub.dev badge to its package page.',
  );
}

void checkAnalysisOptions(String directory, Map config, {bool private = false}) {
  final app = private && directory != '.';
  final include = app ? path.posix.relative('analysis_options.yaml', from: directory) : 'package:lints/core.yaml';
  require(config['include'] == include, '$directory must include $include.');
  if (app) {
    require(!config.containsKey('formatter'), '$directory must inherit the workspace formatter.');
  } else if (!private) {
    // Pana sees the package archive without the workspace above it.
    final expected = loadYaml(_read('analysis_options.yaml'))['formatter'] as Map;
    final actual = config['formatter'];
    require(
      actual is Map &&
          actual.length == expected.length &&
          expected.entries.every((entry) => actual[entry.key] == entry.value),
      'Copy the workspace formatter settings into $directory/analysis_options.yaml.',
    );
  }
}

void checkOwner(String directory, {bool private = false}) {
  final spec = manifest(directory);
  final prefix = directory == '.' ? '' : '$directory/';
  require((spec['publish_to'] == 'none') == private, 'Wrong publish_to in ${prefix}pubspec.yaml.');
  require(!spec.containsKey('dependency_overrides'), 'Keep overrides out of ${prefix}pubspec.yaml.');
  if (directory != '.') {
    require(spec['resolution'] == 'workspace', 'Set resolution: workspace in ${prefix}pubspec.yaml.');
  }
  require(
    spec['dev_dependencies']?['lints'] == manifest('.')['dev_dependencies']['lints'],
    'Align lints in $directory.',
  );
  checkAnalysisOptions(directory, loadYaml(_read('${prefix}analysis_options.yaml')), private: private);
  final environment = spec['environment'];
  final current = Version.parse(Platform.version.split(' ').first);
  require(VersionConstraint.parse(environment['sdk']).allows(current), '$directory must support Dart $current.');
  if (!private) {
    checkLibrarySdk(directory, environment, flutter: spec['dependencies']?['flutter'] != null);
  } else if (directory != '.') {
    require(
      environment['flutter'] == '>=$flutterPin' && environment['sdk'] == manifest('.')['environment']['sdk'],
      'Align the development SDK constraints for $directory with the root.',
    );
  }
}

void checkLibrarySdk(String directory, Map environment, {required bool flutter}) {
  require(environment['sdk'] == '>=3.13.7 <4.0.0', 'Align the Dart SDK constraint in $directory.');
  require(environment['flutter'] == (flutter ? '>=3.47.9' : null), 'Check the Flutter SDK constraint in $directory.');
}

void checkScreenshots(Object? entries, String directory) {
  if (entries is! List || entries.length != screenshotFiles.length) {
    throw StateError('List all three screenshots in $directory/pubspec.yaml.');
  }
  final descriptions = <String>{};
  for (final (i, name) in screenshotFiles.indexed) {
    final entry = entries[i];
    final path = 'screenshots/$name';
    if (entry is! Map || entry['path'] != path) {
      throw StateError('Expected $path at position ${i + 1} in $directory/pubspec.yaml.');
    }
    final description = entry['description'];
    require(
      description is String &&
          description.trim().isNotEmpty &&
          description.length <= 160 &&
          descriptions.add(description.trim()),
      'Give $directory/$path a distinct caption of 1–160 characters.',
    );
  }
}

void checkPackage(Package p, Set<String> tracked) {
  final dir = p.directory;
  final spec = p.spec;
  checkOwner(dir);
  for (final file in [
    'lib/${p.name}.dart',
    'LICENSE',
    'CHANGELOG.md',
    'README.md',
    'pubspec.yaml',
    'analysis_options.yaml',
    '.pubignore',
    for (final name in screenshotFiles) 'screenshots/$name',
    if (p.pure) 'tool/screenshots.dart',
    if (p.pure) 'tool/core_smoke.dart' else 'test/release.dart',
    if (p.pure) 'example/main.dart' else 'example/lib/main.dart',
  ]) {
    require(tracked.contains('$dir/$file'), 'Track $dir/$file.');
  }
  require(tracked.any((f) => f.startsWith('$dir/test/') && f.endsWith('_test.dart')), 'Missing tests in $dir.');
  require(
    spec['name'] == p.name &&
        spec['homepage'] == repository &&
        spec['repository'] == '$repository/tree/main/$dir' &&
        spec['issue_tracker'] == '$repository/issues',
    'Check name and repository metadata in $dir/pubspec.yaml.',
  );
  checkScreenshots(spec['screenshots'], dir);
  final readme = _read('$dir/README.md');
  checkInstallation(p.name, readme, pure: p.pure);
  for (final image in spec['screenshots'] as List) {
    final path = image['path'];
    checkPng(File('$dir/$path'));
    if (path != 'screenshots/screenshot.png') {
      require(
        readme.contains('![${image['description']}]($rawFiles$dir/$path)'),
        'Match the $path link and caption in $dir/README.md.',
      );
    }
  }
  if (p.pure) {
    require(spec['dependencies']?['flutter'] == null, 'Keep Flutter out of ${p.name}.');
  } else {
    require(Version.parse(p.minimum) <= Version.parse(flutterPin), '${p.name} requires a newer SDK than the pin.');
    require(p.apps.contains('$dir/example'), 'Missing Flutter example for ${p.name}.');
  }
  for (final dependency in (spec['dependencies'] as Map? ?? {}).entries) {
    if (dependency.key.toString().startsWith('any_')) {
      require(dependency.value is String, 'Use a hosted constraint for ${dependency.key} in $dir.');
      final version = manifest('packages/${dependency.key}')['version'];
      require(
        VersionConstraint.parse(dependency.value).allows(Version.parse(version)),
        '${dependency.key} $version does not satisfy ${p.name}.',
      );
    }
  }
  checkChangelog(p.name, p.version, _read('$dir/CHANGELOG.md'));
  for (final app in p.apps) {
    checkOwner(app, private: true);
    final appSpec = manifest(app);
    require(
      appSpec['name'] == '${p.name}_${path.basename(app)}' && appSpec['dependencies'][p.name]?['path'] == '..',
      'Check the application name and local dependency in $app.',
    );
    for (final file in [
      'web/index.html',
      'lib/main.dart',
      'lib/demo_palette.dart',
      'test/release.dart',
      'tool/screenshots.dart',
    ]) {
      require(tracked.contains('$app/$file'), 'Track $app/$file.');
    }
    require(tracked.any((f) => f.startsWith('$app/test/') && f.endsWith('_test.dart')), 'Missing app tests in $app.');
  }
}

void checkTrackedFiles(Set<String> files, Iterable<String> workspace) {
  require(files.contains('pubspec.lock'), 'Track the root workspace lockfile.');
  final members = workspace.map((dir) => path.posix.join(dir, 'pubspec.yaml')).map(path.posix.normalize).toSet();
  for (final file in files) {
    switch (path.basename(file)) {
      case 'pubspec.yaml':
        require(members.remove(file), 'Missing workspace member for $file.');
      case 'pubspec.lock':
        require(file == 'pubspec.lock', 'Unexpected nested lockfile $file.');
      case 'pubspec_overrides.yaml':
        throw StateError('Unexpected override $file.');
    }
    require(!file.contains('/.github/workflows/'), 'Move $file to the repository workflows.');
  }
  require(members.isEmpty, 'Untracked workspace manifests: ${members.join(', ')}.');
}

Iterable<String> workspaceDirectories() {
  // Let Pub expand the globs, including nested examples and the site.
  final result = Process.runSync(Platform.resolvedExecutable, [
    'pub',
    'workspace',
    'list',
    '--json',
  ], stdoutEncoding: utf8);
  if (result.exitCode != 0) throw StateError(result.stderr.toString());
  final members = jsonDecode(result.stdout as String)['packages'] as List;
  return members.map((member) => path.posix.joinAll(path.split(path.relative(member['path']))));
}

void checkMetadata() {
  final git = Process.runSync('git', ['ls-files', '-z'], stdoutEncoding: utf8);
  if (git.exitCode != 0) throw StateError(git.stderr.toString());
  final files = (git.stdout as String).split('\x00').where((file) => file.isNotEmpty).toSet();
  final entries = packages;
  checkTrackedFiles(files, workspaceDirectories());
  checkOwner('.', private: true);
  final catalogue = _read('README.md');
  for (final p in entries) {
    require(catalogue.contains('](https://pub.dev/packages/${p.name})'), 'Link ${p.name} on pub.dev in README.md.');
    checkPackage(p, files);
  }
  checkLinks({for (final file in files.where((file) => file.endsWith('.md'))) file: _read(file)}, files);
  print('Verified the workspace, ${entries.length} libraries, their apps and documentation links.');
}
