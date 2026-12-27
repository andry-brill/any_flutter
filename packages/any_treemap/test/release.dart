import 'package:any_treemap/any_treemap.dart';

import 'support/layout_strategies.dart';

void checkLibrary() {
  final tree = TreemapNormalizer.normalize(
    TreemapNode(
      key: 'root',
      children: [
        TreemapNode(key: 'a', label: 'Small', weight: 1),
        TreemapNode(key: 'b', label: 'Large', weight: 3),
      ],
    ),
  );
  const viewport = TreemapBounds.fromLTWH(10, 30, 200, 100);
  for (final strategy in layoutStrategies) {
    final snapshot = TreemapLayoutEngine<String>().layout(
      tree: tree,
      viewport: viewport,
      config: TreemapLayoutConfig(
        policy: TreemapLayoutPolicy(rootRule: TreemapLayoutRule(strategy: strategy)),
      ),
    );
    if (snapshot.visibleNodes.length != 2 || snapshot.hitTest(0, 0) != null) {
      throw StateError('$strategy: unexpected tile count or hit outside the viewport');
    }
    for (final (key, label, area) in [('a', 'Small', 5000.0), ('b', 'Large', 15000.0)]) {
      final tile = snapshot.index[TreemapKey.source(key)]!;
      final bounds = tile.bounds;
      final hit = snapshot.hitTest(bounds.centerX, bounds.centerY);
      if (bounds.area != area || !identical(hit, tile) || hit?.node?.label != label) {
        throw StateError('$strategy: incorrect area, label or hit target for $key');
      }
    }
  }
}
