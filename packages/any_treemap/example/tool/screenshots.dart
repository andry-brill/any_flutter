import 'package:any_treemap/any_treemap.dart';
import 'package:any_treemap_example/demo_palette.dart';
import 'package:any_treemap_example/showcase/data.dart';
import 'package:any_treemap_example/showcase/sales.dart';
import 'package:any_treemap_example/showcase/settings.dart';
import 'package:any_treemap_example/showcase/spending.dart';
import 'package:any_treemap_example/showcase/storage.dart';
import 'package:flutter_test/flutter_test.dart' show addTearDown;
import 'package:material_ui/material_ui.dart';

Map<String, Widget> screenshots(BuildContext context, Widget Function(int, List<(String, Widget)>) gallery) {
  final sales = TreemapNormalizer.prepare(salesSource(0));
  final storage = TreemapNormalizer.prepare(storageSource());
  TreemapController<String> focus(TreemapData<String> data, String key) {
    final controller = TreemapController<String>()
      ..synchronize(data.tree!)
      ..zoomTo(key);
    addTearDown(controller.dispose);
    return controller;
  }

  const appearance = Appearance(labelPadding: 7, labelSize: 16);
  return {
    'screenshot': gallery(1, [('', _groups())]),
    'overview': spendingBreakdown(
      groupBuilder: (group, subtotal, chart) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            spacing: 12,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text.rich(
                  TextSpan(
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: DemoColors.text),
                    children: [
                      TextSpan(text: group),
                      TextSpan(
                        text: '  $subtotal',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: DemoColors.gray),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(child: chart),
            ],
          ),
        ),
      ),
    ),
    'overview_2': Column(
      spacing: 14,
      children: [
        SizedBox(
          height: 502,
          child: gallery(1, [
            (
              'Drill-down and color scale',
              salesChart(
                sales,
                focus(sales, 'region-0'),
                appearance,
                const SalesOptions(animate: false),
                sizing: const TreemapSizing.allocated(),
              ),
            ),
          ]),
        ),
        Expanded(
          child: gallery(1, [
            (
              'Small files grouped by size',
              storageChart(
                storage,
                focus(storage, 'folder-0'),
                appearance,
                const StorageOptions(height: 134, animate: false, separateHidden: true),
              ),
            ),
          ]),
        ),
      ],
    ),
  };
}

Widget _groups() => TreemapChart<String>(
  data: TreemapNormalizer.prepare(spendingSource()),
  layout: const TreemapLayoutConfig(innerSpacing: 16, maxVisibleDepth: 1),
  tiles: TreemapBuilderTileLayer(
    builder: (_, group, _) => DecoratedBox(
      decoration: BoxDecoration(color: group.color! as Color, borderRadius: BorderRadius.circular(22)),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              group.label!,
              style: const TextStyle(fontSize: 59, fontWeight: FontWeight.bold, color: DemoColors.text),
            ),
          ),
        ),
      ),
    ),
  ),
);
