import 'package:any_layout_engine/any_layout_engine.dart';
import 'package:test/test.dart';

class _CountingTree extends LayoutTree {
  int visits = 0;
  @override
  List<Object> children(Object node) {
    visits++;
    return super.children(node);
  }
}

void main() {
  test('a stretched row places its descendants only after the line height is known', () {
    for (final width in [const Dimension.px(100), const Dimension.percent(.5)]) {
      final tree = LayoutTree(), calls = <LayoutInput>[];
      final leaf = tree.leaf(
        style: const NodeStyle(width: Dimension.px(100), height: Dimension.px(10)),
        measure: (input) {
          calls.add(input);
          return const Measurement(100, 10);
        },
      );
      final row = tree.flex(
        style: NodeStyle(width: width),
        children: [leaf],
      );
      final tall = tree.leaf(
        style: const NodeStyle(width: Dimension.px(20), height: Dimension.px(50)),
      );
      final root = tree.flex(children: [row, tall]);
      for (final query in QueryKind.values) {
        calls.clear();
        final result = computeLayout(tree, root, LayoutInput(query: query));
        expect(result[row].rect.height, 50);
        expect(result[leaf].rect.height, 10);
        expect(result[tall].rect.x, 100);
        if (query == QueryKind.live) {
          expect(calls.single.key, result[leaf].offer.key);
          expect(calls.single.y.basis, 50);
        } else {
          expect(calls, isEmpty);
        }
      }
    }
  });

  test('a percentage sibling does not cause a second layout of a definite subtree', () {
    for (final axis in LayoutAxis.values) {
      final tree = _CountingTree(), calls = <LayoutInput>[];
      final line = FlexStyle(axis: axis, align: AlignmentMode.start);
      final row = axis == LayoutAxis.horizontal;
      NodeStyle extent(Dimension value) =>
          row ? NodeStyle(width: value, minWidth: zero) : NodeStyle(height: value, minHeight: zero);
      final fixed = extent(const Dimension.px(100));
      final leaf = tree.leaf(
        style: fixed,
        measure: (input) {
          calls.add(input);
          return const Measurement(100, 100);
        },
      );
      var branch = leaf;
      const depth = 12;
      for (var i = 0; i < depth; i++) {
        branch = tree.flex(style: fixed, layout: line, children: [branch]);
      }
      final relative = tree.leaf(style: extent(const Dimension.percent(.5)));
      final inner = tree.flex(layout: line, children: [branch, relative]);
      final root = tree.flex(layout: line, children: [inner]);
      for (final query in QueryKind.values) {
        tree.visits = 0;
        calls.clear();
        final result = computeLayout(tree, root, LayoutInput(query: query));
        final rect = result[relative].rect;
        expect(row ? rect.x : rect.y, closeTo(200 / 3, 1e-9));
        expect(row ? rect.width : rect.height, closeTo(100 / 3, 1e-9));
        expect(calls.single.query, query);
        expect(calls.single.key, result[leaf].offer.key);
        expect(tree.visits, lessThanOrEqualTo(depth + 3));
      }
    }
  });

  test('an unbounded row allocates its nested row before resolving percentage widths', () {
    final tree = LayoutTree();
    final fixed = tree.leaf(
      style: const NodeStyle(width: Dimension.px(100), minWidth: zero),
    );
    final relative = tree.leaf(
      style: const NodeStyle(width: Dimension.percent(.5), minWidth: zero),
    );
    final row = tree.flex(children: [fixed, relative]);
    final outer = tree.flex(children: [row]);
    for (final query in QueryKind.values) {
      final result = computeLayout(tree, outer, LayoutInput(query: query));
      expect(result[row].rect.width, 100);
      expect(result[row].offer.x.exact, 100);
      expect(result[fixed].rect.width, closeTo(200 / 3, 1e-9));
      expect(result[relative].rect.x, closeTo(200 / 3, 1e-9));
      expect(result[relative].rect.width, closeTo(100 / 3, 1e-9));
    }
  });

  test('ordinary Flex sizing and stretch use live measurements without a speculative probe', () {
    final tree = LayoutTree(), offers = <LayoutInput>[];
    final label = tree.leaf(
      style: const NodeStyle(minWidth: zero),
      measure: (input) {
        offers.add(input);
        return Measurement(input.x.constrain(120), input.y.constrain(12));
      },
    );
    final icon = tree.leaf(
      style: const NodeStyle(width: Dimension.px(20), height: Dimension.px(30), flex: FlexChild(shrink: 0)),
    );
    final row = tree.flex(children: [label, icon]);
    for (final query in QueryKind.values) {
      offers.clear();
      final result = computeLayout(tree, row, LayoutInput(x: const AxisOffer.tight(80), query: query));
      expect(offers.map((i) => i.query), everyElement(query));
      expect(offers.first.x.max, double.infinity);
      expect(offers.length, inInclusiveRange(2, 3));
      expect(offers[1].x.exact, 60);
      expect((result[label].rect.width, result[label].rect.height), (60, 30));
      expect(result[icon].rect.x, 60);
      if (query == QueryKind.live) expect(offers.last.key, result[label].offer.key);
    }
  });

  test('bounded rows propagate size requests without laying out every subtree at every level', () {
    for (final depth in [8, 16, 32]) {
      final tree = _CountingTree(), offers = <LayoutInput>[];
      const flexible = NodeStyle(minWidth: zero);
      final label = tree.leaf(
        style: flexible,
        measure: (input) {
          offers.add(input);
          return Measurement(input.x.constrain(160), 10);
        },
      );
      var root = label;
      for (var level = 0; level < depth; level++) {
        root = tree.flex(
          style: flexible,
          layout: const FlexStyle(align: AlignmentMode.start),
          children: [
            root,
            tree.leaf(
              style: const NodeStyle(width: Dimension.px(1), minWidth: zero, flex: FlexChild(shrink: 0)),
            ),
          ],
        );
      }
      for (final query in QueryKind.values) {
        tree.visits = 0;
        offers.clear();
        final result = computeLayout(tree, root, LayoutInput(x: const AxisOffer.tight(80), query: query));
        expect(result.nodes.length, 2 * depth + 1);
        expect(result[label].rect.width, 80 - depth);
        expect(offers.map((i) => i.query), everyElement(query));
        expect(offers.last.key, result[label].offer.key);
        expect(tree.visits, lessThanOrEqualTo(3 * depth), reason: 'Container visits at depth $depth');
      }
    }
  });

  test('nested auto-sized rows measure and place descendants with bounded work per node', () {
    for (final depth in [5, 8, 12]) {
      final tree = _CountingTree();
      var preferredWidth = 9.0;
      var liveMeasurements = 0;
      final leaf = tree.leaf(
        measure: (offer) {
          if (offer.query == QueryKind.live) liveMeasurements++;
          return Measurement(offer.x.constrain(preferredWidth), 10);
        },
      );
      var root = leaf;
      for (var level = 0; level < depth; level++) {
        root = tree.flex(
          children: [
            root,
            tree.leaf(style: const NodeStyle(width: Dimension.px(1))),
          ],
        );
      }
      for (final width in [9.0, 22.0]) {
        preferredWidth = width;
        tree.visits = 0;
        liveMeasurements = 0;
        final result = computeLayout(tree, root, const LayoutInput());
        expect(result[root].rect.width, width + depth);
        expect(result[leaf].rect.width, width);
        expect(liveMeasurements, 1);
        expect(result.nodes.length, 2 * depth + 1);
        expect(tree.visits, lessThanOrEqualTo(8 * depth), reason: 'Container visits at depth $depth');
      }
    }
  });
  test('only a changed stretch allocation establishes a percentage basis for descendants', () {
    for (final tallerSibling in [false, true]) {
      final tree = LayoutTree();
      final leaf = tree.leaf(
        style: const NodeStyle(width: Dimension.px(10), height: Dimension.percent(.25)),
        measure: (_) => const Measurement(10, 30),
      );
      final inner = tree.flex(children: [leaf]);
      final root = tree.flex(
        children: [
          inner,
          if (tallerSibling)
            tree.leaf(
              style: const NodeStyle(width: Dimension.px(10), height: Dimension.px(80)),
            ),
        ],
      );
      final result = computeLayout(tree, root, const LayoutInput());
      expect(result[inner].offer.y.exact, tallerSibling ? 80 : null);
      expect(result[leaf].rect.height, tallerSibling ? 20 : 30);
    }
  });
  test('zero basis retains the automatic minimum, fitting auto bases skip intrinsic probes', () {
    final tree = LayoutTree();
    var intrinsic = 0;
    Measurement measure(LayoutInput i) {
      if (i.x.intrinsic == IntrinsicSize.minContent) {
        intrinsic++;
        return const Measurement(30, 10);
      }
      return const Measurement(40, 10);
    }

    final natural = tree.leaf(measure: measure);
    final row = tree.flex(children: [natural]);
    computeLayout(tree, row, LayoutInput.tight(width: 80, height: 10));
    expect(intrinsic, 0);
    final zeroBasis = tree.leaf(
      style: NodeStyle(flex: FlexChild(basis: zero, grow: 1)),
      measure: measure,
    );
    final narrow = tree.flex(children: [zeroBasis]);
    expect(computeLayout(tree, narrow, LayoutInput.tight(width: 10, height: 10))[zeroBasis].rect.width, 30);
    expect(intrinsic, 1);
  });
  test('fractional shrink factors below one leave part of the deficit as overflow', () {
    final t = LayoutTree();
    Object item() => t.leaf(
      style: NodeStyle(
        flex: FlexChild(basis: const Dimension.px(100), shrink: .25),
        minWidth: zero,
      ),
    );
    final a = item(), b = item(), root = t.flex(children: [a, b]);
    final r = computeLayout(t, root, LayoutInput.tight(width: 100, height: 10));
    expect(r[a].rect.width, 75);
    expect(r[b].rect.width, 75);
    expect(r[root].overflow.width, 150);
  });
  test('a specified width caps the content-based minimum of a shrinking box', () {
    final t = LayoutTree();
    final a = t.leaf(
      style: const NodeStyle(width: Dimension.px(100)),
      measure: (i) => Measurement(i.x.intrinsic == IntrinsicSize.minContent ? 10 : 100, 10),
    );
    final root = t.flex(children: [a]);
    expect(computeLayout(t, root, LayoutInput.tight(width: 25, height: 10))[a].rect.width, 25);
  });
  test('automatic minimum, explicit zero, freeze and scaled numeric shrink', () {
    for (final zeroMin in [true, false]) {
      final t = LayoutTree();
      Object item(double basis, double min) => t.leaf(
        style: NodeStyle(
          flex: FlexChild(basis: Dimension.px(basis)),
          minWidth: zeroMin ? zero : auto,
        ),
        measure: (i) => Measurement(i.x.intrinsic == IntrinsicSize.minContent ? min : basis, 10),
      );
      final a = item(100, 80), b = item(50, 10);
      final root = t.flex(children: [a, b]);
      final r = computeLayout(t, root, LayoutInput.tight(width: 100, height: 10));
      expect(r[a].rect.width, closeTo(zeroMin ? 200 / 3 : 80, 1e-8));
      expect(r[b].rect.right, closeTo(100, 1e-9));
    }
  });
  test('wrapping, reversed lines, baseline and cross stretch', () {
    final t = LayoutTree();
    Object item(double h, double baseline, {AlignmentMode? align}) => t.leaf(
      style: NodeStyle(
        flex: FlexChild(basis: const Dimension.px(30), align: align),
      ),
      measure: (i) => Measurement(30, h, baseline: baseline),
    );
    final a = item(10, 8), b = item(20, 16), c = item(4, 3, align: AlignmentMode.stretch);
    final root = t.flex(
      layout: FlexStyle(wrap: Wrapping.reverse, align: AlignmentMode.baseline, lineGap: 2),
      children: [a, b, c],
    );
    final r = computeLayout(t, root, LayoutInput.tight(width: 62, height: 50, baseline: BaselineKind.alphabetic));
    expect(r[a].rect.x, 0);
    expect(r[c].rect.y, 0);
    expect(r[c].rect.height, 16);
    expect(r[a].rect.y + 8, r[b].rect.y + 16);
  });
  test('auto margins take space before justification, nested percentages and fractional edges', () {
    final t = LayoutTree();
    final inner = t.leaf(
      style: const NodeStyle(width: Dimension.percent(.5), height: Dimension.px(2)),
    );
    final nested = t.flex(
      style: const NodeStyle(
        width: Dimension.percent(.5),
        margin: Edges(start: auto),
      ),
      children: [inner],
    );
    final root = t.flex(
      layout: FlexStyle(justify: AlignmentMode.center),
      children: [nested],
    );
    final r = computeLayout(t, root, LayoutInput.tight(width: 101, height: 9), round: true);
    expect(r[nested].rect.x, 51);
    expect(r[nested].rect.right, 101);
    expect(r[inner].rect.width, 25);
    expect(const Dimension.percent(.5).resolve(null), null);
    expect(const Dimension.percent(.5).resolve(0), 0);
  });
  test('overflow includes reversed children outside the border box', () {
    final t = LayoutTree();
    final child = t.leaf(
      style: NodeStyle(width: Dimension.px(40), flex: FlexChild(shrink: 0)),
    );
    final root = t.flex(layout: FlexStyle(reverse: true), children: [child]);
    final r = computeLayout(t, root, LayoutInput.tight(width: 10, height: 20));
    expect(r[root].overflow.x, -30);
    expect(r[root].overflow.width, 40);
  });
}
