import 'package:any_layout_engine/any_layout_engine.dart';

/// Exercise production layout with Dart assertions disabled, including in AOT.
void main() {
  final tree = LayoutTree();
  const tile = NodeStyle(width: Dimension.px(50), height: Dimension.px(20));
  final first = tree.leaf(style: tile);
  final second = tree.leaf(style: tile);
  final children = [first, second];
  final wrap = tree.wrap(
    layout: const WrapStyle(direction: FlowDirection.rtl, gap: 7, runGap: 13),
    children: children,
  );
  final wide = computeLayout(tree, wrap, LayoutInput.tight(width: 107, height: 60));
  final narrow = computeLayout(tree, wrap, LayoutInput.tight(width: 106, height: 60, query: QueryKind.dry));
  if (wide[first].rect.x != 57 ||
      wide[second].rect.x != 0 ||
      wide[second].rect.y != 0 ||
      narrow[first].rect.x != 56 ||
      narrow[second].rect.x != 56 ||
      narrow[second].rect.y != 33) {
    throw StateError('RTL wrapping failed at the exact fit boundary.');
  }

  final row = tree.flex(layout: FlexStyle(gap: -4), children: children);
  final fit = computeLayout(tree, row, LayoutInput.tight(width: 100, height: 20));
  if (fit[first].rect.width != 50 || fit[second].rect.x != 50 || fit[second].rect.right != 100) {
    throw StateError('Negative spacing must resolve to zero.');
  }
  final grid = tree.grid(
    layout: GridStyle(columns: const [Track.fr(1), Track.fr(2)], columnGap: 6),
    children: children,
  );
  final result = computeLayout(tree, grid, LayoutInput.tight(width: 186, height: 50));
  if (result[grid].columns[0] != 60 || result[grid].columns[1] != 120 || result[second].rect.x != 66) {
    throw StateError('Fractional grid sizing changed.');
  }
  for (final invalid in [double.nan, double.infinity, double.negativeInfinity]) {
    try {
      GridStyle(columnGap: invalid);
    } on ArgumentError {
      continue;
    }
    throw StateError('Accepted non-finite column gap $invalid.');
  }
}
