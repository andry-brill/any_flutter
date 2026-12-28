import 'dart:convert';
import 'dart:io';

import 'package:any_layout_engine/any_layout_engine.dart';

import 'console.dart';

void main(List<String> args) {
  final columns = args.length == 1 ? int.tryParse(args.single) : null;
  if (args.isNotEmpty && (columns == null || columns < minColumns || columns > maxColumns)) {
    stderr.writeln('Usage: dart run example/main.dart [columns from $minColumns to $maxColumns]');
    exitCode = 64;
    return;
  }
  _checkGeometry();
  stdout.encoding = utf8;
  stdout.writeln(renderConsole(columns: columns));
}

void _checkGeometry() {
  final tree = LayoutTree();
  final title = tree.leaf(
    measure: (input) {
      final width = input.x.constrain(84);
      return Measurement(width, input.y.constrain(width < 84 ? 24 : 12));
    },
  );
  final icon = tree.leaf(
    style: const NodeStyle(width: Dimension.px(12), height: Dimension.px(12)),
  );
  const padded = NodeStyle(padding: Edges.all(Dimension.px(2)));
  final row = tree.flex(
    style: padded,
    layout: const FlexStyle(align: AlignmentMode.center),
    children: [icon],
  );
  final grid = tree.grid(
    style: padded,
    layout: GridStyle(columns: const [Track.auto(), Track.fr(1)], columnGap: 12),
    children: [title, row],
  );
  final wide = computeLayout(tree, grid, LayoutInput.tight(width: 200, height: 40));
  final columns = wide[grid].columns;
  assert(columns[0] == 84 && columns[1] == 100); // 200 − 4 padding − 12 gap − 84 title = 100.
  final rowBox = wide[row].rect;
  assert(rowBox.x == 98 && rowBox.y == 2);
  assert(rowBox.width == 100 && rowBox.height == 36);
  final iconBox = wide[icon].rect;
  assert(iconBox.x == 2 && iconBox.y == 12); // Relative to the row.

  final narrow = computeLayout(tree, grid, LayoutInput.tight(width: 120, height: 40, query: QueryKind.dry));
  assert(narrow[row].rect.width == 20);
  assert(wide[row].rect.width == 100); // The earlier snapshot still describes the wider grid.

  final label = tree.leaf(
    style: const NodeStyle(
      minWidth: Dimension.px(60),
      flex: FlexChild(basis: Dimension.px(120)),
    ),
  );
  final action = tree.leaf(
    style: const NodeStyle(
      minWidth: zero,
      flex: FlexChild(basis: Dimension.px(120), shrink: FlexShrink.auto),
    ),
    measure: (offer) => Measurement(offer.x.constrain(offer.x.max < 90 ? 24 : 120), 12),
  );
  final toolbar = tree.flex(children: [label, action]);
  final compact = computeLayout(tree, toolbar, LayoutInput.tight(width: 100, height: 12));
  assert(compact[action].rect.width == 24);
  assert(compact[label].rect.width == 76); // The action accepted 24 of its 40 px offer.

  final headline = tree.leaf(measure: (_) => const Measurement(120, 40));
  final chart = tree.leaf(
    style: const NodeStyle(flex: FlexChild(remainingMin: RemainingMin.grow)),
    measure: (input) => Measurement(120, input.y.constrain(260)),
  );
  final column = tree.flex(
    layout: const FlexStyle(axis: LayoutAxis.vertical, gap: 10),
    children: [headline, chart],
  );
  final scrolling = computeLayout(tree, column, const LayoutInput(y: AxisOffer(min: 200)));
  assert(scrolling[chart].offer.y.min == 150 && scrolling[chart].offer.y.max.isInfinite);
  assert(scrolling[column].rect.height == 310);
  final bounded = computeLayout(tree, column, const LayoutInput(y: AxisOffer(min: 200, max: 280)));
  assert(bounded[chart].rect.height == 230);
}
