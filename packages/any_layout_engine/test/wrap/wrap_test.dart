import 'package:any_layout_engine/any_layout_engine.dart';
import 'package:test/test.dart';

void main() {
  final tree = LayoutTree();
  Object box(double width, {double height = 20, WrapChild wrap = const WrapChild(), double? baseline}) => tree.leaf(
    style: NodeStyle(wrap: wrap),
    measure: (offer) => Measurement(width, height, baseline: baseline),
  );
  LayoutResult solve(Object root, double width, {QueryKind query = QueryKind.live}) => computeLayout(
    tree,
    root,
    LayoutInput(
      x: AxisOffer(max: width),
      query: query,
    ),
  );

  test('loose content width, adjacent gaps, precision, RTL and stable measurements', () {
    var preferred = 50.0;
    final first = tree.leaf(
      measure: (offer) {
        expect(offer.x.min, 0);
        expect(offer.y.max, double.infinity);
        return Measurement(preferred, 20);
      },
    );
    final second = box(50, wrap: const WrapChild(gapBefore: 7));
    final root = tree.wrap(
      layout: const WrapStyle(gap: 2, runGap: 13, direction: FlowDirection.rtl),
      children: [first, second],
    );
    for (final query in QueryKind.values) {
      final wide = solve(root, 107, query: query);
      expect(wide[first].rect.x, 57);
      expect(wide[second].rect.x, 0);
      expect(wide[root].runs.single.bounds.width, 107);
      expect(solve(root, 107 - 1e-12, query: query)[root].runs, hasLength(1));
      final narrow = solve(root, 106, query: query);
      expect((narrow[second].rect.x, narrow[second].rect.y), (0, 33));
      expect(narrow[root].rect.height, 53);
      expect(solve(root, double.infinity, query: query)[root].runs, hasLength(1));
      preferred = 55;
      expect(solve(root, 107, query: query)[root].runs, hasLength(2));
      expect(wide[root].runs.single.children.last.bounds.x, 0);
      expect(() => wide[root].runs.clear(), throwsUnsupportedError);
      expect(() => wide[root].runs.first.children.clear(), throwsUnsupportedError);
      preferred = 50;
    }
  });

  test('fixed rows have independent weights, vertical centering and empty tracks', () {
    final items = [box(1, wrap: const WrapChild(flex: 2)), box(40, height: 10), box(1), box(1), box(1)];
    final root = tree.wrap(layout: const WrapStyle(columns: 2, gap: 5), children: items);
    final layout = solve(root, 125);
    expect(items.map((item) => layout[item].rect.width), [80, 40, 60, 60, 60]);
    expect(layout[items[1]].rect.y, 5);
    expect(layout[root].rect.width, 125);
    expect(() => solve(root, double.infinity), throwsArgumentError);
    expect(
      () => solve(
        tree.wrap(
          layout: const WrapStyle(columns: 2),
          children: [box(10, wrap: const WrapChild(span: 3))],
        ),
        125,
      ),
      throwsArgumentError,
    );
  });

  test('spans occupy internal gaps and their additional columns have unit weight', () {
    final tail = box(80, wrap: const WrapChild(span: 2));
    final root = tree.wrap(
      layout: const WrapStyle(columns: 3, gap: 10),
      children: [for (var i = 0; i < 4; i++) box(20), tail],
    );
    final intrinsic = computeLayout(
      tree,
      root,
      const LayoutInput(
        x: AxisOffer(intrinsic: IntrinsicSize.maxContent),
        query: QueryKind.dry,
      ),
    );
    expect(intrinsic[root].rect.width, 125);
    for (final query in QueryKind.values) {
      final layout = solve(root, 125, query: query);
      expect(layout[tail].rect.width, 80);
      expect(layout[root].runs.last.children.last.span, 2);
    }
    final weighted = box(10, wrap: const WrapChild(span: 2, flex: 2));
    final row = tree.wrap(layout: const WrapStyle(columns: 3, gap: 10), children: [weighted, box(20)]);
    expect(solve(row, 120)[weighted].rect.width, 85);
  });

  test('collapse only counts content and excludes invisible overflow and baselines', () {
    final items = [for (var i = 0; i < 5; i++) box(50, height: i == 3 ? 500 : 20, baseline: i == 3 ? 17 : null)];
    final action = box(50, baseline: 8, wrap: const WrapChild(isOverflow: true));
    Object wrap(bool expanded) => tree.wrap(
      layout: WrapStyle(gap: 4, runGap: 4, maxRuns: 2, expanded: expanded),
      children: [...items, action],
    );
    final root = wrap(false);
    final collapsed = solve(root, 120);
    expect(collapsed[root].collapsible, isTrue);
    expect(collapsed[root].visibleCount, 3);
    expect(collapsed[root].runs.last.children.map((c) => c.index), [2, 5]);
    expect(collapsed[root].runs.last.children.last.isOverflow, isTrue);
    expect(collapsed[items.last].visible, isFalse);
    expect(collapsed[root].baselineChild, action);
    expect(collapsed[root].baseline, 32);
    expect(collapsed[root].overflow.height, 44);
    expect(collapsed[root].rect.height, 44);
    final expanded = wrap(true);
    final all = solve(expanded, 120);
    expect(all[expanded].visibleCount, 5);
    expect(all[action].visible, isTrue);
    expect(all[expanded].runs, hasLength(3));
    expect(solve(root, 300)[action].visible, isFalse);
    expect(solve(root, 50)[root].visibleCount, 1);
  });

  test('each run owns its cross alignment and first baseline', () {
    for (final align in [
      AlignmentMode.start,
      AlignmentMode.center,
      AlignmentMode.end,
      AlignmentMode.stretch,
      AlignmentMode.baseline,
    ]) {
      final small = box(15, height: 10, baseline: 7);
      final tall = box(15, height: 20, baseline: 13);
      final next = box(25, height: 12);
      final root = tree.wrap(
        layout: WrapStyle(align: align, runGap: 3),
        children: [small, tall, next],
      );
      final result = solve(root, 30);
      final y = switch (align) {
        AlignmentMode.center => 5,
        AlignmentMode.end => 10,
        AlignmentMode.baseline => 6,
        _ => 0,
      };
      expect(result[small].rect.y, y, reason: align.name);
      expect(result[small].rect.height, align == AlignmentMode.stretch ? 20 : 10);
      expect(result[root].baseline, 7 + y);
      expect(result[next].rect.y, 23);
      expect(result[next].rect.height, 12);
    }
  });

  test('empty, limited without action and oversized children', () {
    final empty = tree.wrap(children: const []);
    expect(solve(empty, 80)[empty].rect.height, 0);
    final first = box(200);
    final wrap = tree.wrap(layout: const WrapStyle(maxRuns: 1), children: [first, box(20)]);
    final result = solve(wrap, 80);
    expect(result[first].rect.width, 80);
    expect(result[wrap].visibleCount, 1);
  });

  test('intrinsic widths include the authored action before layout determines visibility', () {
    final action = box(45, wrap: const WrapChild(isOverflow: true));
    final root = tree.wrap(layout: const WrapStyle(gap: 5, maxRuns: 1), children: [box(20), box(30), action]);
    for (final type in [IntrinsicSize.minContent, IntrinsicSize.maxContent]) {
      final layout = computeLayout(
        tree,
        root,
        LayoutInput(
          x: AxisOffer(intrinsic: type),
          query: QueryKind.dry,
        ),
      );
      expect(layout[root].rect.width, type == IntrinsicSize.minContent ? 45 : 95);
    }
    final live = solve(root, 55);
    expect(live[root].rect.width, 55);
    expect(live[action].visible, isFalse);
    expect(live[root].runs.single.children, hasLength(2));
  });

  test('natural intrinsic widths omit gaps and snapshots respect padding and rounding', () {
    final root = tree.wrap(
      style: const NodeStyle(padding: Edges.all(Dimension.px(2))),
      layout: const WrapStyle(gap: 10),
      children: [box(25.4), box(30)],
    );
    for (final type in [IntrinsicSize.minContent, IntrinsicSize.maxContent]) {
      final r = computeLayout(
        tree,
        root,
        LayoutInput(
          x: AxisOffer(intrinsic: type),
          query: QueryKind.dry,
        ),
      );
      expect(r[root].rect.width, type == IntrinsicSize.minContent ? 34 : 59.4);
    }
    final row = computeLayout(tree, root, const LayoutInput(), round: true)[root].runs.single;
    expect((row.bounds.x, row.bounds.y, row.bounds.width), (2, 2, 65));
    expect(row.children.last.bounds.x, 37);
  });
}
