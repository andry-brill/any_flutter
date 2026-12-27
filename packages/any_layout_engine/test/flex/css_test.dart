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
