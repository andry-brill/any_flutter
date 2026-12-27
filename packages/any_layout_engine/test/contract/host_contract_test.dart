import 'package:any_layout_engine/any_layout_engine.dart';
import 'package:test/test.dart';

class ExternalHost implements LayoutHost {
  bool liveOnly = false;
  final live = <LayoutInput>[], dry = <LayoutInput>[];
  @override
  NodeStyle style(Object id) => id == 'root'
      ? const NodeStyle()
      : const NodeStyle(
          minWidth: zero,
          flex: FlexChild(shrink: FlexShrink.auto),
        );
  @override
  ContainerStyle? containerStyle(Object id) => id == 'root' ? const FlexStyle(align: AlignmentMode.start) : null;
  @override
  List<Object> children(Object id) => id == 'root' ? ['paragraph'] : [];
  @override
  Measurement measure(Object id, LayoutInput input) {
    if (input.query == QueryKind.dry && liveOnly) throw UnsupportedMeasurement('Live only');
    (input.query == QueryKind.live ? live : dry).add(input);
    final width = input.x.constrain(160);
    return Measurement(
      width,
      width < 160 ? 32 : 16,
      baseline: input.baseline == null
          ? null
          : input.baseline == BaselineKind.alphabetic
          ? 11
          : 14,
    );
  }
}

void main() {
  test('one node style supplies geometry and parent metadata to every builder', () {
    final tree = LayoutTree();
    const style = NodeStyle(
      width: Dimension.px(48),
      height: Dimension.px(20),
      minWidth: Dimension.px(30),
      maxWidth: Dimension.px(60),
      minHeight: Dimension.px(10),
      maxHeight: Dimension.px(24),
      padding: Edges.all(Dimension.px(2)),
      border: Edges.all(Dimension.px(1)),
      margin: Edges.all(Dimension.px(4)),
      sizing: BoxSizing.contentBox,
      aspectRatio: 2,
      flex: FlexChild(grow: 2),
      cell: Cell(columnStart: 2),
      wrap: WrapChild(span: 2),
    );
    final leaf = tree.leaf(style: style),
        row = tree.flex(style: style, children: []),
        grid = tree.grid(style: style, children: []),
        wrap = tree.wrap(style: style, children: []);
    expect(tree.containerStyle(leaf), isNull);
    expect(tree.containerStyle(row), isA<FlexStyle>());
    expect(tree.containerStyle(grid), isA<GridStyle>());
    expect(tree.containerStyle(wrap), isA<WrapStyle>());
    for (final id in [leaf, row, grid, wrap]) {
      expect(tree.style(id), same(style));
      final geometry = computeLayout(tree, id, const LayoutInput())[id].rect;
      expect((geometry.width, geometry.height), (54, 26));
    }
  });

  test('the same node style supports distinct Flex and Grid child layouts', () {
    final tree = LayoutTree();
    const shared = NodeStyle(width: Dimension.px(100), height: Dimension.px(30), padding: Edges.all(Dimension.px(5)));
    const flexLayout = FlexStyle(gap: 4);
    final gridLayout = GridStyle(columns: const [Track.px(30), Track.fr(1)], columnGap: 2);
    const item = NodeStyle(width: Dimension.px(10));
    final first = tree.leaf(style: item), second = tree.leaf(style: item);
    final row = tree.flex(style: shared, layout: flexLayout, children: [first, second]);
    final grid = tree.grid(style: shared, layout: gridLayout, children: [first, second]);
    expect(tree.style(row), same(shared));
    expect(tree.style(grid), same(shared));
    expect(tree.containerStyle(row), same(flexLayout));
    expect(tree.containerStyle(grid), same(gridLayout));
    expect(computeLayout(tree, row, const LayoutInput())[second].rect.x, 19);
    expect(computeLayout(tree, grid, const LayoutInput())[second].rect.x, 37);
  });

  test('external host keeps live geometry and state across other widths and unsupported queries', () {
    final host = ExternalHost();
    LayoutResult solve(double w, QueryKind q) =>
        computeLayout(host, 'root', LayoutInput(x: AxisOffer.tight(w), query: q, baseline: BaselineKind.ideographic));
    for (final w in [160.0, 80.0, 160.0]) {
      host.live.clear();
      final live = solve(w, QueryKind.live);
      final saved = List.of(host.live);
      expect(saved.length, lessThanOrEqualTo(2));
      expect(live['paragraph'].offer.key, saved.last.key);
      expect(live['paragraph'].rect.width, w);
      expect(live['root'].baseline, 14);
      final other = solve(w == 80 ? 160 : 80, QueryKind.dry);
      expect(other['paragraph'].rect.height, w == 80 ? 16 : 32);
      expect(host.live, saved);
      host.liveOnly = true;
      expect(() => solve(72, QueryKind.dry), throwsA(isA<UnsupportedMeasurement>()));
      expect(host.live, saved);
      expect(live['root'].rect.height, w == 80 ? 32 : 16);
      expect(solve(w, QueryKind.live)['paragraph'].rect.width, w);
      host.liveOnly = false;
    }
  });
  test('loose flex allocation is an upper offer for the native Flutter role', () {
    final tree = LayoutTree(),
        item = tree.leaf(
          style: NodeStyle(flex: FlexChild(basis: zero, grow: 1, looseAllocation: true)),
          measure: (i) => Measurement(i.x.constrain(12), 10),
        );
    final root = tree.flex(children: [item]);
    final r = computeLayout(tree, root, LayoutInput.tight(width: 80, height: 10));
    expect(r[item].offer.x.max, 80);
    expect(r[item].offer.x.min, 0);
    expect(r[item].rect.width, 12);
  });
  test('a shrink-wrapped flex reports the occupied width to its parent for dry and live layout', () {
    final tree = LayoutTree();
    final child = tree.leaf(
      style: const NodeStyle(flex: FlexChild(basis: Dimension.px(80), looseAllocation: true)),
      measure: (i) => Measurement(i.x.constrain(24), 10),
    );
    final group = tree.flex(children: [child]);
    final next = tree.leaf(style: const NodeStyle(width: Dimension.px(12)));
    final root = tree.flex(layout: const FlexStyle(gap: 4), children: [group, next]);
    for (final query in QueryKind.values) {
      final result = computeLayout(tree, root, LayoutInput(query: query));
      expect(result[group].rect.width, 24);
      expect(result[next].rect.x, 28);
      expect(result[root].rect.width, 40);
    }
  });
  test('an unbounded flex keeps a live-only child at its natural size without a second tight offer', () {
    final tree = LayoutTree(), calls = <LayoutInput>[];
    final child = tree.leaf(
      measure: (i) {
        if (i.query == QueryKind.dry) throw UnsupportedMeasurement('Live only');
        calls.add(i);
        return Measurement(i.x.constrain(36), i.y.constrain(12));
      },
    );
    final root = tree.flex(children: [child]);
    final result = computeLayout(tree, root, const LayoutInput(y: AxisOffer.tight(20)));
    expect(calls.single.x.max, double.infinity);
    expect(calls.single.y.exact, 20);
    expect(result[child].offer.key, calls.single.key);
    expect(result[root].rect.width, 36);
  });
  test('a live leaf inside a column in a row always receives a full layout request', () {
    final tree = LayoutTree(), live = <LayoutInput>[];
    final leaf = tree.leaf(
      style: const NodeStyle(height: Dimension.px(12), minHeight: zero),
      measure: (input) {
        if (input.preferredAxis != null) throw UnsupportedMeasurement('Requires a full layout');
        if (input.query == QueryKind.live) live.add(input);
        return Measurement(input.x.constrain(30), 12);
      },
    );
    final column = tree.flex(
      layout: const FlexStyle(axis: LayoutAxis.vertical, align: AlignmentMode.start),
      children: [leaf],
    );
    final row = tree.flex(
      layout: const FlexStyle(align: AlignmentMode.start),
      children: [column],
    );
    LayoutResult solve(QueryKind query) =>
        computeLayout(tree, row, LayoutInput(x: const AxisOffer.tight(80), query: query));
    final result = solve(QueryKind.live);
    expect((result[leaf].rect.width, result[leaf].rect.height), (30, 12));
    expect(result[column].rect.width, 30);
    expect(live.last.key, result[leaf].offer.key);
    final saved = List.of(live);
    expect(() => solve(QueryKind.dry), throwsA(isA<UnsupportedMeasurement>()));
    expect(live, saved);
    expect(solve(QueryKind.live)[row].rect.height, 12);
  });

  test('fixed leaf skips dry probes and commits the final live offer', () {
    final tree = LayoutTree(), calls = <LayoutInput>[];
    final leaf = tree.leaf(
      style: const NodeStyle(width: Dimension.px(12), height: Dimension.px(8)),
      measure: (i) {
        calls.add(i);
        return const Measurement(12, 8);
      },
    );
    computeLayout(tree, leaf, const LayoutInput(query: QueryKind.dry));
    expect(calls, isEmpty);
    final result = computeLayout(tree, leaf, const LayoutInput());
    expect(calls.single.key, result[leaf].offer.key);
  });
  test('rejects invalid grid placements and allocator inputs', () {
    void layoutCell(Cell cell) {
      final tree = LayoutTree();
      final root = tree.grid(
        children: [tree.leaf(style: NodeStyle(cell: cell))],
      );
      computeLayout(tree, root, const LayoutInput());
    }

    layoutCell(const Cell(columnStart: -1, columnSpan: 2));
    final invalidPlacement = throwsA(anyOf(isA<AssertionError>(), isA<ArgumentError>()));
    expect(() => layoutCell(Cell(columnStart: 0)), invalidPlacement);
    expect(() => layoutCell(Cell(rowStart: 0)), invalidPlacement);
    expect(() => layoutCell(Cell(columnSpan: 0)), invalidPlacement);
    expect(() => layoutCell(Cell(rowSpan: -1)), invalidPlacement);
    expect(() => GridStyle(rowGap: double.nan), throwsArgumentError);
    expect(() => Track.repeat(0, const [Track.fr(1)]), throwsArgumentError);
  });

  test('Flex layout rejects invalid dynamic settings with or without assertions', () {
    void layoutFlex({FlexChild? flex, FlexStyle style = const FlexStyle()}) {
      final tree = LayoutTree();
      final root = tree.flex(
        layout: style,
        children: [tree.leaf(style: NodeStyle(flex: flex))],
      );
      computeLayout(tree, root, const LayoutInput());
    }

    final invalid = throwsA(anyOf(isA<AssertionError>(), isA<ArgumentError>()));
    expect(() => layoutFlex(flex: FlexChild(weight: double.infinity)), invalid);
    expect(() => layoutFlex(flex: FlexChild(weight: 0)), invalid);
    expect(() => layoutFlex(flex: FlexChild(grow: -1)), invalid);
    expect(() => layoutFlex(flex: FlexChild(shrink: double.nan)), invalid);
    expect(() => layoutFlex(flex: FlexChild(gapBefore: double.infinity)), invalid);
    expect(
      () => layoutFlex(flex: FlexChild(adaptive: AdaptiveSize(expanded: 100, threshold: 20, compact: 30))),
      invalid,
    );
    expect(() => layoutFlex(style: FlexStyle(gap: double.negativeInfinity)), invalid);
    expect(() => layoutFlex(style: FlexStyle(lineGap: double.nan)), invalid);
    expect(() => layoutFlex(flex: FlexChild(shrink: double.negativeInfinity)), invalid);
    expect(() => layoutFlex(flex: FlexChild(grow: double.infinity)), invalid);
    layoutFlex(
      flex: const FlexChild(shrink: FlexShrink.auto, adaptive: AdaptiveSize(expanded: 100, threshold: 90, compact: 24)),
      style: const FlexStyle(wrap: Wrapping.wrap),
    );
  });
}
