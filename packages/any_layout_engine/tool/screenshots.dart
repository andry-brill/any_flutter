import 'package:any_layout_engine/any_layout_engine.dart';

import '../example/console.dart';

export '../example/console.dart' show strokes;

/// Plain terminal cells. The workspace renders these without adding a Flutter dependency here.
Map<String, List<(String, List<String>)>> terminalScreenshots() {
  final rows = renderConsole().split('\n').where((line) => line.startsWith('[')).toList();
  return {
    // Spans of 4, 8 and 4 cells put every digit on a whole cell.
    'screenshot': [('', renderGrid(17, numbered: true))],
    'overview': [
      ('Flex with middle ellipsis', rows.take(3).toList()),
      ('Flex with compact labels', rows.skip(3).toList()),
    ],
    'overview_2': [
      ('Named grid areas', renderGrid(45)),
      ('Wrap with overflow', [...wrapRows(expanded: false), '', ...wrapRows(expanded: true)]),
    ],
  };
}

List<String> wrapRows({required bool expanded}) {
  const labels = ['Home', 'Food', 'Travel', 'Health', 'Savings', 'Projects', 'Bills', 'Rent'];
  final tree = LayoutTree();
  final wrap = tree.wrap(
    layout: WrapStyle(gap: 1, maxRuns: 1, expanded: expanded),
    children: [
      for (final label in labels)
        tree.leaf(
          style: NodeStyle(width: Dimension.px(label.length + 2.0), height: const Dimension.px(1)),
        ),
      tree.leaf(
        style: NodeStyle(
          width: Dimension.px(expanded ? 10 : 4),
          height: const Dimension.px(1),
          wrap: const WrapChild(isOverflow: true),
        ),
      ),
    ],
  );
  final result = computeLayout(tree, wrap, const LayoutInput(x: AxisOffer.tight(41)))[wrap];
  final action = expanded ? 'Collapse' : '+${labels.length - result.visibleCount}';
  return [
    for (final run in result.runs)
      [for (final cell in run.children) '[${cell.isOverflow ? action : labels[cell.index]}]'].join(' '),
  ];
}
