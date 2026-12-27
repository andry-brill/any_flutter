import 'package:any_treemap/any_treemap.dart';
import 'package:material_ui/material_ui.dart';

import '../demo_palette.dart';
import 'chart_parts.dart';
import 'data.dart';
import 'settings.dart';

Widget spendingChart(
  TreemapData<String> data,
  TreemapController<String> controller,
  Appearance appearance,
  SpendingOptions options, {
  Key? chartKey,
}) {
  final tree = data.tree;
  final total = tree == null ? 0.0 : tree.totals[tree.root.key]!;
  String share(double weight) => '${(total == 0 ? 0 : weight / total * 100).toStringAsFixed(1)}%';
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      demoChart(
        key: chartKey,
        data: data,
        controller: controller,
        appearance: appearance,
        layout: TreemapLayoutConfig(
          outerPadding: TreemapInsets.all(appearance.padding),
          innerSpacing: appearance.gap,
          levelPadding: const TreemapInsets.all(6),
          maxVisibleDepth: options.visibleDepth,
        ),
        scale: categoryScale(),
        formatValue: money,
        selection: true,
        navigation: true,
        animate: options.animate,
        parents: true,
        surrounding: TreemapSurroundingGrid(top: breadcrumbs(appearance)),
        centered: options.centered,
        labelValue: (details) => switch (options.values) {
          ValueDisplay.amount => money(details.weight),
          ValueDisplay.percentage => share(details.weight),
          ValueDisplay.both => '${money(details.weight)} · ${share(details.weight)}',
        },
        tooltipValue: (details) => '${money(details.weight)} · ${share(details.weight)} of monthly spending',
      ),
      if (options.selectionDetails && data.issues.isEmpty)
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final key = controller.selectedKeys.firstOrNull;
            final node = tree?.nodes[key];
            return Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 16),
              child: Text(
                node == null
                    ? 'Select a group or category to explore it. Select an expense to see its share.'
                    : '${node.label}  ·  ${money(tree!.totals[key]!)}  ·  ${share(tree.totals[key]!)} of total',
                key: const ValueKey('selection-details'),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            );
          },
        ),
    ],
  );
}

/// A compact view of the same spending data with a separate card for each group.
Widget spendingBreakdown({required Widget Function(String group, String subtotal, Widget chart) groupBuilder}) {
  final data = TreemapNormalizer.prepare(spendingSource());
  final tree = data.tree!;
  final total = tree.totals[tree.root.key]!;

  Widget category(BuildContext context, TreemapNodeDetails<String> item, Set<TreemapVisualState> states) {
    final color = item.isAggregate ? DemoColors.tint(DemoColors.green, .16) : item.color! as Color;
    final accent = item.node?.key == 'groceries' ? DemoColors.green : DemoColors.blue;
    final share = (item.weight / total * 100).toStringAsFixed(1);
    final (icon, size) = switch (item.node?.key) {
      'housing' => (Icons.home_rounded, 32.0),
      'groceries' => (Icons.shopping_cart_rounded, 22.0),
      'transport' => (Icons.directions_bus_rounded, 19.0),
      _ => (null, 19.0),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: item.weight > total / 3 ? DemoColors.tint(color, .72) : color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) Icon(icon, color: accent, size: size * 2.3),
              Text(
                item.label ?? 'Other',
                style: TextStyle(color: DemoColors.text, fontSize: size, fontWeight: FontWeight.w700, height: 1.25),
              ),
              Text(
                '${money(item.weight)} · $share%',
                style: TextStyle(color: DemoColors.text, fontSize: size * 0.85, height: 1.3),
              ),
            ],
          ),
        ),
      ),
    );
  }

  return TreemapChart<String>(
    data: data,
    layout: const TreemapLayoutConfig(
      innerSpacing: 14,
      maxVisibleDepth: 1,
      policy: TreemapLayoutPolicy(rootRule: TreemapLayoutRule(strategy: TreemapLayoutStrategy.binaryByCount())),
    ),
    tiles: TreemapBuilderTileLayer(
      builder: (context, group, states) {
        final strategy = switch (group.node!.key) {
          'spending-home' => const TreemapLayoutStrategy<String>.strip(flowAxis: TreemapAxis.vertical),
          'spending-food' => const TreemapLayoutStrategy<String>.dice(),
          _ => const TreemapLayoutStrategy<String>.slice(),
        };
        final chart = TreemapChart<String>(
          data: TreemapNormalizer.prepare(group.node!),
          layout: TreemapLayoutConfig(
            innerSpacing: 8,
            // Group small tiles when there is too little room for both lines.
            minimumArea: 8400,
            nodeStrategy: const TreemapNodeStrategy.readable(),
            maxVisibleDepth: 1,
            policy: TreemapLayoutPolicy(rootRule: TreemapLayoutRule(strategy: strategy)),
          ),
          tiles: TreemapBuilderTileLayer(builder: category),
        );
        return groupBuilder(group.label!, money(group.weight), chart);
      },
    ),
  );
}
