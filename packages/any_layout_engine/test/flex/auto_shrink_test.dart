import 'package:any_layout_engine/any_layout_engine.dart';
import 'package:test/test.dart';

void main() {
  test('both peers see the space left after fixed content, margins and gaps before one compacts', () {
    for (final query in QueryKind.values) {
      for (final reverse in [false, true]) {
        final tree = LayoutTree();
        final labelOffers = <double>[], actionOffers = <double>[];
        Object button(List<double> offers, double Function(double) width) => tree.leaf(
          style: const NodeStyle(
            minWidth: zero,
            margin: Edges(start: Dimension.px(2), end: Dimension.px(3)),
            flex: FlexChild(shrink: FlexShrink.auto),
          ),
          measure: (input) {
            expect(input.query, query);
            expect(input.x.min, 0);
            offers.add(input.x.max);
            return Measurement(input.x.constrain(width(input.x.max)), 20);
          },
        );
        final label = button(labelOffers, (_) => 160);
        final action = button(actionOffers, (width) => width < 110 ? 40 : 120);
        final fixed = tree.leaf(
          style: const NodeStyle(width: Dimension.px(24), flex: FlexChild(shrink: 0)),
        );
        final row = tree.flex(
          layout: const FlexStyle(gap: 8),
          children: reverse ? [fixed, action, label] : [label, action, fixed],
        );
        final result = computeLayout(tree, row, LayoutInput.tight(width: 250, height: 20, query: query));
        expect(labelOffers.first, 200);
        expect(actionOffers, [200, 100]);
        expect([result[label].rect.width, result[action].rect.width, result[fixed].rect.width], [160, 40, 24]);
      }
    }
  });

  test('a wrapping Flex reserves no width for a sibling on another line', () {
    final tree = LayoutTree(), offers = <double>[];
    final fixed = tree.leaf(
      style: const NodeStyle(width: Dimension.px(70), height: Dimension.px(10), flex: FlexChild(shrink: 0)),
    );
    final button = tree.leaf(
      style: const NodeStyle(
        minWidth: zero,
        margin: Edges(end: Dimension.px(4)),
        flex: FlexChild(shrink: FlexShrink.auto),
      ),
      measure: (input) {
        offers.add(input.x.max);
        return Measurement(input.x.constrain(80), 10);
      },
    );
    final row = tree.flex(
      layout: const FlexStyle(wrap: Wrapping.wrap, gap: 6, align: AlignmentMode.start),
      children: [fixed, button],
    );
    final result = computeLayout(tree, row, LayoutInput.tight(width: 100, height: 20));
    expect(offers, [96]);
    expect([result[button].rect.x, result[button].rect.width], [0, 80]);
    expect(result[button].rect.y, greaterThan(0));
  });

  test('Flex measures the basis and allocation in the requested mode', () {
    for (final query in QueryKind.values) {
      for (final bounded in [false, true]) {
        final tree = LayoutTree(), offers = <LayoutInput>[];
        final button = tree.leaf(
          style: NodeStyle(
            minWidth: zero,
            flex: FlexChild(shrink: bounded ? FlexShrink.auto : 1, looseAllocation: true),
          ),
          measure: (input) {
            offers.add(input);
            return Measurement(input.x.constrain(400), 20);
          },
        );
        final title = tree.leaf(
          style: const NodeStyle(
            minWidth: zero,
            flex: FlexChild(basis: Dimension.px(100)),
          ),
        );
        final row = tree.flex(children: [button, title]);
        final result = computeLayout(tree, row, LayoutInput.tight(width: 200, height: 20, query: query));
        expect(offers.map((i) => i.query), [query, query]);
        expect(offers.first.x.max, bounded ? 200 : double.infinity);
        // The unbounded 400:100 basis must survive until the numeric split.
        final expected = bounded ? 200 * 2 / 3 : 160.0;
        expect(offers.last.x.max, closeTo(expected, 1e-9));
        expect(result[button].rect.width, closeTo(expected, 1e-9));
        expect(result[title].rect.width, closeTo(200 - expected, 1e-9));
      }
    }
  });

  test('an auto item still measures its full natural size on an unbounded axis', () {
    for (final query in QueryKind.values) {
      final tree = LayoutTree(), offers = <LayoutInput>[];
      final child = tree.leaf(
        style: const NodeStyle(
          minWidth: zero,
          flex: FlexChild(shrink: FlexShrink.auto),
        ),
        measure: (input) {
          offers.add(input);
          return Measurement(input.x.constrain(400), 20);
        },
      );
      final row = tree.flex(children: [child]);
      final result = computeLayout(tree, row, LayoutInput(query: query));
      expect(offers.single.x.max, double.infinity);
      expect(offers.single.query, query);
      expect(result[child].rect.width, 400);
    }
  });

  test('a mixed line refits minima, then reopens the title when the button releases', () {
    for (final release in [false, true]) {
      final tree = LayoutTree(), offers = <double>[];
      final title = tree.leaf(
        style: const NodeStyle(
          minWidth: Dimension.px(60),
          flex: FlexChild(basis: Dimension.px(120)),
        ),
      );
      final button = tree.leaf(
        style: const NodeStyle(
          minWidth: zero,
          flex: FlexChild(basis: Dimension.px(120), shrink: FlexShrink.auto),
        ),
        measure: (input) {
          offers.add(input.x.max);
          return Measurement(input.x.constrain(release ? 24 : 120), 10);
        },
      );
      final row = tree.flex(children: [title, button]);
      for (final (width, offer, titleWidth) in [
        (150.0, 75.0, release ? 120.0 : 75.0),
        (100.0, 40.0, release ? 76.0 : 60.0),
      ]) {
        offers.clear();
        final r = computeLayout(tree, row, LayoutInput.tight(width: width, height: 10));
        expect(offers, [offer]);
        expect([r[title].rect.width, r[button].rect.width], [titleWidth, release ? 24 : offer]);
      }
    }
  });

  test('successive minima freeze in one line and infeasible minima overflow', () {
    final t = LayoutTree();
    final children = [
      for (final minimum in [70.0, 45.0, 0.0])
        t.leaf(
          style: NodeStyle(
            minWidth: Dimension.px(minimum),
            flex: const FlexChild(basis: Dimension.px(100)),
          ),
        ),
    ];
    final row = t.flex(children: children);
    final r = computeLayout(t, row, LayoutInput.tight(width: 150, height: 10));
    expect(children.map((c) => r[c].rect.width), [70, 45, 35]);
    expect(computeLayout(t, row, LayoutInput.tight(width: 30, height: 10))[row].overflow.width, 115);
  });

  test('declared thresholds protect expanded controls and prefer to keep the earlier child expanded', () {
    final tree = LayoutTree();
    Object action(double preferred, double threshold) => tree.leaf(
      style: NodeStyle(
        minWidth: zero,
        flex: FlexChild(
          shrink: FlexShrink.auto,
          adaptive: AdaptiveSize(expanded: preferred, compact: 24, threshold: threshold),
        ),
      ),
      measure: (i) => Measurement(i.x.constrain(i.x.max < threshold ? 24 : preferred), 10),
    );
    final search = action(160, 60), filter = action(100, 90);
    final row = tree.flex(children: [search, filter]);
    for (final (width, expected) in [
      (200.0, [100, 100]),
      (150.0, [60, 90]),
      (149.0, [125, 24]),
      (150.0, [60, 90]),
    ]) {
      final r = computeLayout(tree, row, LayoutInput.tight(width: width, height: 10));
      expect([r[search].rect.width, r[filter].rect.width], expected);
    }
    final reversed = tree.flex(children: [filter, search]);
    final small = computeLayout(tree, reversed, LayoutInput.tight(width: 100, height: 10));
    expect([small[filter].rect.width, small[search].rect.width], [24, 76]);
  });

  test('undeclared auto peers get capped shares and redistribute one release at a time', () {
    final t = LayoutTree();
    var preferred = 160.0;
    final title = t.leaf(
      style: const NodeStyle(
        minWidth: zero,
        flex: FlexChild(shrink: FlexShrink.auto),
      ),
      measure: (i) => Measurement(i.x.constrain(preferred), 10),
    );
    Object action() => t.leaf(
      style: const NodeStyle(
        minWidth: zero,
        flex: FlexChild(shrink: FlexShrink.auto),
      ),
      measure: (i) => Measurement(i.x.constrain(i.x.max < 90 ? 24 : 100), 10),
    );
    final a = action(), b = action();
    for (final order in [
      [title, a],
      [a, title],
    ]) {
      final row = t.flex(children: order);
      for (final (width, sizes) in [
        (150.0, [126, 24]),
        (180.0, [90, 90]),
        (150.0, [126, 24]),
      ]) {
        final r = computeLayout(t, row, LayoutInput.tight(width: width, height: 10));
        expect([r[title].rect.width, r[a].rect.width], sizes);
      }
    }
    final tail = t.leaf(
      style: const NodeStyle(width: Dimension.px(10), flex: FlexChild(shrink: 0)),
    );
    final row = t.flex(children: [a, title, b, tail]);
    LayoutResult solve() => computeLayout(t, row, LayoutInput.tight(width: 150, height: 10));
    final r = solve();
    expect([r[a].rect.width, r[title].rect.width, r[b].rect.width, r[tail].rect.x], [24, 92, 24, 140]);
    preferred = 12;
    expect(solve()[title].rect.width, 12);
  });

  test('finite weights divide the auto budget after numeric allocation on either axis', () {
    for (final axis in LayoutAxis.values) {
      final t = LayoutTree();
      Object item(double shrink, double weight) => t.leaf(
        style: NodeStyle(
          minWidth: zero,
          minHeight: zero,
          flex: FlexChild(basis: const Dimension.px(90), shrink: shrink, weight: weight),
        ),
        measure: (i) => Measurement(i.x.constrain(90), i.y.constrain(90)),
      );
      final children = [item(1, 1), item(FlexShrink.auto, 1), item(FlexShrink.auto, 2)];
      final root = t.flex(
        layout: FlexStyle(axis: axis, reverse: true),
        children: children,
      );
      final r = computeLayout(t, root, LayoutInput.tight(width: 135, height: 135));
      expect(children.map((c) => axis == LayoutAxis.horizontal ? r[c].rect.width : r[c].rect.height), [45, 30, 60]);
    }
  });

  test('auto peer weights remain proportional at the extremes of finite doubles', () {
    for (final (first, second, widths) in [
      (double.maxFinite, double.maxFinite, [75, 75]),
      (double.maxFinite, 1.0, [100, 50]),
      (double.minPositive, double.minPositive, [75, 75]),
    ]) {
      final tree = LayoutTree();
      final children = [
        for (final weight in [first, second])
          tree.leaf(
            style: NodeStyle(
              minWidth: zero,
              flex: FlexChild(basis: const Dimension.px(100), shrink: FlexShrink.auto, weight: weight),
            ),
            measure: (input) => Measurement(input.x.constrain(100), 10),
          ),
      ];
      final line = tree.flex(children: children);
      final r = computeLayout(tree, line, LayoutInput.tight(width: 150, height: 10));
      expect(children.map((c) => r[c].rect.width), widths);
    }
  });

  test('a large finite numeric shrink still shares a line with auto', () {
    for (final factor in [1e305, double.maxFinite]) {
      final tree = LayoutTree();
      final children = [
        for (final shrink in [factor, FlexShrink.auto])
          tree.leaf(
            style: NodeStyle(
              minWidth: zero,
              flex: FlexChild(basis: const Dimension.px(100), shrink: shrink),
            ),
            measure: (input) => Measurement(input.x.constrain(100), 10),
          ),
      ];
      final row = tree.flex(children: children);
      final r = computeLayout(tree, row, LayoutInput.tight(width: 80, height: 10));
      expect(children.map((id) => r[id].rect.width), [0, 80]);
    }
  });

  test('endpoint gaps across spacers, growth, wrapping and unbounded offers', () {
    final t = LayoutTree();
    Object item(double extent, {double gap = 0}) => t.leaf(
      style: NodeStyle(
        minWidth: zero,
        flex: FlexChild(shrink: FlexShrink.auto, gapBefore: gap),
      ),
      measure: (i) => Measurement(i.x.constrain(extent), 10),
    );
    Object spacer(double weight) => t.leaf(
      style: NodeStyle(
        minWidth: zero,
        flex: FlexChild(basis: zero, grow: weight, isSpacer: true, gapBefore: 0),
      ),
    );
    final children = [item(40), spacer(1), item(180, gap: 4), spacer(2)];
    final root = t.flex(children: children);
    for (final (width, expected) in [
      (284.0, [40, 20, 180, 40]),
      (128.0, [40, 0, 84, 0]),
      (64.0, [30, 0, 30, 0]),
    ]) {
      final r = computeLayout(t, root, LayoutInput.tight(width: width, height: 10));
      expect(children.map((c) => r[c].rect.width), expected);
    }
    final natural = computeLayout(t, root, const LayoutInput());
    expect(natural[root].rect.width, 224);
    final wrapped = t.flex(
      layout: const FlexStyle(wrap: Wrapping.wrap),
      children: children,
    );
    final w = computeLayout(t, wrapped, LayoutInput.tight(width: 120, height: 20));
    expect([w[children[2]].rect.x, w[children[2]].rect.y, w[children[2]].rect.width], [0, 10, 120]);
  });
}
