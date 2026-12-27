import 'package:any_layout_engine/any_layout_engine.dart';
import 'package:test/test.dart';

// Also run with dart run --no-enable-asserts test/contract/gap_test.dart.
void main() {
  var assertionsEnabled = false;
  assert(assertionsEnabled = true);

  if (assertionsEnabled) {
    test('negative Grid, Flex and Wrap gaps assert in debug', () {
      final throwsAssertionError = throwsA(isA<AssertionError>());
      expect(() => GridStyle(columnGap: -1), throwsAssertionError);
      expect(() => GridStyle(rowGap: -1), throwsAssertionError);
      expect(() => FlexStyle(gap: -1), throwsAssertionError);
      expect(() => FlexStyle(lineGap: -1), throwsAssertionError);
      expect(() => FlexChild(gapBefore: -1), throwsAssertionError);
      expect(() => WrapStyle(gap: -1), throwsAssertionError);
      expect(() => WrapStyle(runGap: -1), throwsAssertionError);
      expect(() => WrapChild(gapBefore: -1), throwsAssertionError);
    });
  }

  for (final gap in [if (!assertionsEnabled) -10.0, 0.0, 4.0]) {
    final expected = gap < 0 ? 0.0 : gap;
    test('Wrap resolves adjacent and run gaps of $gap', () {
      final tree = LayoutTree();
      final items = [
        for (var i = 0; i < 3; i++)
          tree.leaf(
            style: NodeStyle(wrap: WrapChild(gapBefore: i == 1 ? gap : null)),
            measure: (_) => const Measurement(16, 10),
          ),
      ];
      final root = tree.wrap(
        layout: WrapStyle(gap: gap, runGap: gap),
        children: items,
      );
      final result = computeLayout(tree, root, const LayoutInput(x: AxisOffer(max: 36)));
      expect(result[items[1]].rect.x, 16 + expected);
      expect(result[items[2]].rect.y, 10 + expected);
    });
    test('Grid sizes and places tracks with a gap of $gap', () {
      final tree = LayoutTree();
      final last = tree.leaf(style: const NodeStyle(cell: Cell(rowStart: 2, columnStart: 2)));
      final grid = tree.grid(
        layout: GridStyle(
          columns: [Track.px(16), Track.px(16)],
          rows: [Track.px(10), Track.px(10)],
          columnGap: gap,
          rowGap: gap,
        ),
        children: [last],
      );
      for (final query in QueryKind.values) {
        final result = computeLayout(tree, grid, LayoutInput(query: query));
        expect((result[grid].rect.width, result[grid].rect.height), (32 + expected, 20 + expected));
        expect((result[last].rect.x, result[last].rect.y), (16 + expected, 10 + expected));
      }
    });

    test('Flex wraps and positions lines with a gap of $gap', () {
      final tree = LayoutTree();
      final items = List.generate(
        3,
        (_) => tree.leaf(
          style: const NodeStyle(width: Dimension.px(16), height: Dimension.px(10)),
        ),
      );
      final row = tree.flex(
        layout: FlexStyle(wrap: Wrapping.wrap, gap: gap, lineGap: gap),
        children: items,
      );
      for (final query in QueryKind.values) {
        final result = computeLayout(tree, row, LayoutInput(x: const AxisOffer(max: 36), query: query));
        expect((result[row].rect.width, result[row].rect.height), (32 + expected, 20 + expected));
        expect(result[items[1]].rect.x, 16 + expected);
        expect((result[items[2]].rect.x, result[items[2]].rect.y), (0, 10 + expected));
      }
    });

    test('a gapBefore of $gap overrides the default gap for just one pair', () {
      final tree = LayoutTree();
      Object item([double? before]) => tree.leaf(
        style: NodeStyle(
          width: const Dimension.px(10),
          flex: FlexChild(gapBefore: before),
        ),
      );
      final second = item(gap), third = item();
      final row = tree.flex(layout: const FlexStyle(gap: 7), children: [item(), second, third]);
      final result = computeLayout(tree, row, const LayoutInput());
      expect(result[second].rect.x, 10 + expected);
      expect(result[third].rect.x, 27 + expected);
    });
  }

  test('non-finite gaps are rejected even with assertions disabled', () {
    void flex({FlexStyle style = const FlexStyle(), FlexChild? child}) {
      final tree = LayoutTree();
      final row = tree.flex(
        layout: style,
        children: [tree.leaf(style: NodeStyle(flex: child))],
      );
      computeLayout(tree, row, const LayoutInput());
    }

    void wrap({WrapStyle style = const WrapStyle(), WrapChild child = const WrapChild()}) {
      final tree = LayoutTree();
      final root = tree.wrap(
        layout: style,
        children: [tree.leaf(style: NodeStyle(wrap: child))],
      );
      computeLayout(tree, root, const LayoutInput());
    }

    final invalid = throwsA(anyOf(isA<AssertionError>(), isA<ArgumentError>()));
    for (final value in [double.nan, double.infinity, double.negativeInfinity]) {
      expect(() => GridStyle(columnGap: value), throwsArgumentError);
      expect(() => GridStyle(rowGap: value), throwsArgumentError);
      expect(() => flex(style: FlexStyle(gap: value)), invalid);
      expect(() => flex(style: FlexStyle(lineGap: value)), invalid);
      expect(() => flex(child: FlexChild(gapBefore: value)), invalid);
      expect(() => wrap(style: WrapStyle(gap: value)), invalid);
      expect(() => wrap(style: WrapStyle(runGap: value)), invalid);
      expect(() => wrap(child: WrapChild(gapBefore: value)), invalid);
    }
  });
}
