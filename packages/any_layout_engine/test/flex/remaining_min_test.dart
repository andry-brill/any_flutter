import 'package:any_layout_engine/any_layout_engine.dart';
import 'package:test/test.dart';

void main() {
  for (final axis in LayoutAxis.values) {
    final row = axis == LayoutAxis.horizontal;
    AxisOffer main(LayoutInput input) => row ? input.x : input.y;
    double extent(NodeLayout box) => row ? box.rect.width : box.rect.height;
    Measurement size(double n) => row ? Measurement(n, 24) : Measurement(24, n);

    for (final mode in RemainingMin.values) {
      test('${axis.name} ${mode.name} gets the residual constraints on its first measurement', () {
        final tree = LayoutTree(), offers = <LayoutInput>[];
        var content = 100.0, headline = 40.0;
        final body = tree.leaf(
          style: NodeStyle(flex: FlexChild(remainingMin: mode)),
          measure: (input) {
            offers.add(input);
            return size(main(input).constrain(content));
          },
        );
        final title = tree.leaf(measure: (_) => size(headline));
        const infinity = double.infinity;
        for (final (limit, height, gap, natural) in [
          (infinity, 40.0, 10.0, 100.0),
          (infinity, 40.0, 10.0, 260.0),
          (280.0, 40.0, 10.0, 260.0),
          (280.0, 80.0, 20.0, 140.0),
          (280.0, 210.0, 10.0, 40.0),
          (200.0, 40.0, 10.0, 10.0),
        ]) {
          headline = height;
          content = natural;
          final root = tree.flex(
            layout: FlexStyle(axis: axis, gap: gap),
            children: [body, title],
          );
          final bounds = AxisOffer(min: 200, max: limit);
          const cross = AxisOffer.tight(24);
          final low = (200 - height - gap).clamp(0.0, 200.0);
          final high = mode == RemainingMin.fixed ? low : limit - height - gap;
          final actual = natural.clamp(low, high);
          for (final query in QueryKind.values) {
            offers.clear();
            final result = computeLayout(
              tree,
              root,
              LayoutInput(x: row ? bounds : cross, y: row ? cross : bounds, query: query),
            );
            final offer = main(result[body].offer);
            expect((offer.min, offer.max), (low, high));
            expect(extent(result[body]), actual);
            expect(extent(result[root]), height + gap + actual);
            expect(row ? result[title].rect.x : result[title].rect.y, actual + gap);
            if (query == QueryKind.live || low != high) {
              expect(offers.single.key, result[body].offer.key);
            }
          }
        }
      });
    }
  }

  test('padding, margins, custom gaps and loose sibling sizes reduce both ends of the offer', () {
    final tree = LayoutTree();
    final action = tree.leaf(
      style: const NodeStyle(
        minWidth: zero,
        margin: Edges(start: Dimension.px(3), end: Dimension.px(2)),
        flex: FlexChild(basis: Dimension.px(120), shrink: FlexShrink.auto),
      ),
      measure: (_) => const Measurement(40, 10),
    );
    final body = tree.leaf(
      style: const NodeStyle(
        margin: Edges(end: Dimension.px(8)),
        flex: FlexChild(remainingMin: RemainingMin.grow, gapBefore: 7),
      ),
    );
    final root = tree.flex(
      style: const NodeStyle(padding: Edges.all(Dimension.px(5))),
      layout: const FlexStyle(gap: 50, align: AlignmentMode.start),
      children: [action, body],
    );
    final result = computeLayout(tree, root, const LayoutInput(x: AxisOffer(min: 220, max: 300)));
    expect(result[action].rect.width, 40);
    expect(result[body].rect.x, 57);
    expect((result[body].offer.x.min, result[body].offer.x.max), (150, 230));
    expect(result[root].rect.width, 220);
  });

  test('bounded weighted peers redistribute capped shares and reserve the fixed share during growth', () {
    final tree = LayoutTree();
    Object peer(RemainingMin mode, {double weight = 1, Dimension max = auto}) => tree.leaf(
      style: NodeStyle(
        maxWidth: max,
        flex: FlexChild(remainingMin: mode, weight: weight),
      ),
      measure: (input) => Measurement(input.x.constrain(160), 10),
    );
    final fixed = peer(RemainingMin.fixed, max: const Dimension.px(20));
    final first = peer(RemainingMin.grow), second = peer(RemainingMin.grow, weight: 3);
    final root = tree.flex(children: [fixed, first, second]);
    final result = computeLayout(tree, root, const LayoutInput(x: AxisOffer(min: 180, max: 260)));
    expect(result[fixed].offer.x.exact, 20);
    expect((result[first].offer.x.min, result[first].offer.x.max), (40, 60));
    expect((result[second].offer.x.min, result[second].offer.x.max), (120, 180));
    expect(result[root].rect.width, 240);
    final unlimited = computeLayout(tree, root, const LayoutInput(x: AxisOffer(min: 180)));
    expect(unlimited[first].offer.x.max, double.infinity);
    expect(unlimited[second].offer.x.max, double.infinity);
    expect(unlimited[root].rect.width, 340);
  });

  test('explicit minima reserve room during numeric shrink and can overflow a smaller parent', () {
    final tree = LayoutTree();
    Object sibling() => tree.leaf(
      style: const NodeStyle(
        minWidth: zero,
        flex: FlexChild(basis: Dimension.px(100)),
      ),
    );
    final first = sibling(), last = sibling();
    final item = tree.leaf(
      style: const NodeStyle(
        minWidth: Dimension.px(40),
        maxWidth: Dimension.px(20),
        flex: FlexChild(remainingMin: RemainingMin.fixed),
      ),
    );
    final root = tree.flex(children: [first, item, last]);
    for (final (width, share) in [(160.0, 60.0), (20.0, 0.0)]) {
      final result = computeLayout(tree, root, LayoutInput(x: AxisOffer.tight(width)));
      expect(result[item].offer.x.exact, 40);
      expect(result[first].rect.width, share);
      expect(result[last].rect.width, share);
      expect(result[root].overflow.width, width < 40 ? 40 : width);
    }
  });

  test('ordinary growth runs first and a capped remaining item leaves room for justification', () {
    final tree = LayoutTree();
    final growing = tree.leaf(
      style: const NodeStyle(
        minWidth: zero,
        maxWidth: Dimension.px(60),
        flex: FlexChild(basis: zero, grow: 1),
      ),
    );
    final body = tree.leaf(
      style: const NodeStyle(flex: FlexChild(remainingMin: RemainingMin.fixed)),
    );
    final root = tree.flex(
      layout: const FlexStyle(expandMain: true, justify: AlignmentMode.end),
      children: [growing, body],
    );
    final result = computeLayout(tree, root, const LayoutInput(x: AxisOffer(min: 100, max: 180)));
    expect(result[root].rect.width, 180);
    expect(result[growing].rect.x, 80);
    expect(result[growing].rect.width, 60);
    expect(result[body].offer.x.exact, 40);
  });

  test('a fixed share contributes its floor to a nested basis without laying out its child', () {
    final tree = LayoutTree(), offers = <LayoutInput>[];
    final item = tree.leaf(
      style: const NodeStyle(
        minWidth: Dimension.px(20),
        flex: FlexChild(remainingMin: RemainingMin.fixed, shrink: FlexShrink.auto),
      ),
      measure: (input) {
        offers.add(input);
        return Measurement(input.x.min, 10);
      },
    );
    final inner = tree.flex(
      style: const NodeStyle(minWidth: zero, flex: FlexChild(grow: 1)),
      layout: const FlexStyle(align: AlignmentMode.start),
      children: [
        tree.leaf(style: const NodeStyle(width: Dimension.px(40))),
        item,
      ],
    );
    final spacer = tree.leaf(
      style: const NodeStyle(
        minWidth: zero,
        flex: FlexChild(basis: zero, grow: 1, isSpacer: true),
      ),
    );
    final root = tree.flex(children: [inner, spacer]);
    for (final query in QueryKind.values) {
      offers.clear();
      final result = computeLayout(tree, root, LayoutInput.tight(width: 200, height: 20, query: query));
      expect(result[spacer].rect.width, 70);
      expect(result[inner].rect.width, 130);
      expect(offers.single.x.exact, 90);
      expect(offers.single.key, result[item].offer.key);
    }
  });

  test('an auto peer at its floor waits for releases before taking a final offer', () {
    final tree = LayoutTree(), offers = <LayoutInput>[];
    const flex = FlexChild(basis: Dimension.px(100), shrink: FlexShrink.auto);
    final action = tree.leaf(
      style: const NodeStyle(minWidth: zero, flex: flex),
      measure: (_) => const Measurement(20, 10),
    );
    final title = tree.leaf(
      style: const NodeStyle(minWidth: Dimension.px(60), flex: flex),
      measure: (input) {
        offers.add(input);
        return Measurement(input.x.max, 10);
      },
    );
    final body = tree.leaf(
      style: const NodeStyle(
        minWidth: Dimension.px(40),
        flex: FlexChild(remainingMin: RemainingMin.grow),
      ),
    );
    final root = tree.flex(
      layout: const FlexStyle(align: AlignmentMode.start),
      children: [action, body, title],
    );
    for (final query in QueryKind.values) {
      offers.clear();
      final result = computeLayout(tree, root, LayoutInput(x: const AxisOffer.tight(160), query: query));
      expect(result[body].offer.x.exact, 40);
      expect(result[title].rect.width, 100);
      expect(offers.single.key, result[title].offer.key);
    }
  });

  test('wrapped lines use their own siblings and gaps in RTL', () {
    final tree = LayoutTree();
    Object fixed(double width) => tree.leaf(
      style: NodeStyle(width: Dimension.px(width), height: const Dimension.px(10)),
    );
    Object space() => tree.leaf(
      style: const NodeStyle(flex: FlexChild(remainingMin: RemainingMin.fixed)),
    );
    final a = space(), b = space();
    final root = tree.flex(
      layout: const FlexStyle(wrap: Wrapping.wrap, direction: FlowDirection.rtl, gap: 5, lineGap: 2),
      children: [fixed(70), a, fixed(50), b],
    );
    final result = computeLayout(tree, root, const LayoutInput(x: AxisOffer.tight(100)));
    expect((result[a].rect.x, result[a].rect.y, result[a].offer.x.exact), (0, 0, 25));
    expect((result[b].rect.x, result[b].rect.y, result[b].offer.x.exact), (0, 12, 45));
  });

  test('cross stretch keeps the range and the final measured extent determines the row size', () {
    final tree = LayoutTree();
    final tall = tree.leaf(
      style: const NodeStyle(width: Dimension.px(40), height: Dimension.px(50)),
    );
    final body = tree.leaf(
      style: const NodeStyle(flex: FlexChild(remainingMin: RemainingMin.grow)),
      measure: (input) {
        expect((input.x.min, input.x.max), (150, 230));
        return Measurement(input.y.exact == 50 ? 210 : 160, input.y.constrain(10));
      },
    );
    final root = tree.flex(layout: const FlexStyle(gap: 10), children: [tall, body]);
    for (final query in QueryKind.values) {
      final result = computeLayout(tree, root, LayoutInput(x: const AxisOffer(min: 200, max: 280), query: query));
      expect(result[body].rect.width, 210);
      expect(result[root].rect.width, 260);
    }
  });
}
