import 'dart:io';

import 'src/catalogue.dart';
import 'src/repository.dart';

void main(List<String> args) {
  final original = read('README.md');
  final result = updateCatalogue(original, packages);
  if (original == result) return;
  if (args.contains('--check')) {
    throw StateError('Stale catalogue. Run dart run tool/update_readme.dart.');
  }
  File('README.md').writeAsStringSync(result);
}
