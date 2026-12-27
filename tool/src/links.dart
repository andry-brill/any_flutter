import 'package:markdown/markdown.dart' as md;
import 'package:path/path.dart' as path;

import 'repository.dart';

const sourceOnly = {'any_layout', 'any_layout_engine', 'any_text'};
const rawFiles = 'https://raw.githubusercontent.com/andry-brill/any_flutter/main/';

Iterable<md.Element> _elements(List<md.Node> nodes) sync* {
  for (final node in nodes.whereType<md.Element>()) {
    yield node;
    if (node.children != null) yield* _elements(node.children!);
  }
}

// Validate both the relative links used in the checkout and the absolute links
// used in published READMEs. External sites aren't required for this check.
void checkLinks(Map<String, String> documents, Set<String> files) {
  final targets = <String, Set<String>>{};
  final anchors = <String, Set<String>>{};
  for (final entry in documents.entries) {
    final parser = md.Document(extensionSet: md.ExtensionSet.gitHubFlavored, encodeHtml: false);
    final elements = _elements(parser.parseLines(entry.value.split('\n')));
    final ids = anchors[entry.key] = {};
    final links = targets[entry.key] = {};
    for (final element in elements) {
      final url = element.attributes['href'] ?? element.attributes['src'];
      if (url != null) links.add(url);
      if (RegExp(r'^h[1-6]$').hasMatch(element.tag)) {
        final base = element.textContent.toLowerCase().replaceAll(RegExp(r'[^\w -]'), '').replaceAll(' ', '-');
        var suffix = 0;
        while (!ids.add(suffix == 0 ? base : '$base-$suffix')) {
          suffix++;
        }
      }
    }
  }

  final errors = <String>[];
  for (final entry in targets.entries) {
    for (final url in entry.value) {
      final uri = Uri.parse(url);
      String target;
      if (!uri.hasScheme) {
        target = uri.path.isEmpty
            ? entry.key
            : path.posix.normalize(path.posix.join(path.posix.dirname(entry.key), Uri.decodeComponent(uri.path)));
      } else {
        if (RegExp(r'^https://github.com/andry-brill/any_(?!flutter(?:/|$))').hasMatch(url)) {
          errors.add('${entry.key} links to a previous repository: $url');
        }
        if (sourceOnly.any((name) => url == 'https://pub.dev/packages/$name')) {
          errors.add('${entry.key} links to an unpublished package: $url');
        }
        final prefixes = ['$repository/blob/main/', '$repository/tree/main/', rawFiles].where(url.startsWith);
        if (prefixes.isEmpty) continue;
        target = Uri.decodeComponent(url.substring(prefixes.first.length).split(RegExp('[?#]')).first);
      }
      if (!files.contains(target) && !files.any((file) => file.startsWith('$target/'))) {
        errors.add('${entry.key} links to a missing file: $url');
      } else if (uri.fragment.isNotEmpty &&
          anchors.containsKey(target) &&
          !anchors[target]!.contains(Uri.decodeComponent(uri.fragment))) {
        errors.add('${entry.key} links to a missing heading: $url');
      }
    }
  }
  if (errors.isNotEmpty) throw StateError(errors.join('\n'));
}
