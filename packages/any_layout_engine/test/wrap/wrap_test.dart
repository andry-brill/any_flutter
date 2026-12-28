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

  test('Wrap defaults to start without an override and reserves stretch and baseline for align', () {
    for (final style in const [WrapStyle(), WrapStyle(columns: 2)]) {
      expect(style.justify, AlignmentMode.start);
      expect(style.overflowAlignment, isNull);
      expect(style.alignContent, AlignmentMode.start);
    }
    for (final mode in [AlignmentMode.stretch, AlignmentMode.baseline]) {
      expect(() => WrapStyle(justify: mode), throwsA(isA<AssertionError>()));
      expect(() => WrapStyle(overflowAlignment: mode), throwsA(isA<AssertionError>()));
      expect(() => WrapStyle(alignContent: mode), throwsA(isA<AssertionError>()));
    }
  });

  test('overflowAlignment switches at the wrap boundary and resets when the children fit again', () {
    final first = box(40), second = box(30, wrap: const WrapChild(gapBefore: 6));
    for (final direction in FlowDirection.values) {
      final root = tree.wrap(
        layout: WrapStyle(
          gap: 2,
          runGap: 4,
          justify: AlignmentMode.center,
          overflowAlignment: AlignmentMode.end,
          alignContent: AlignmentMode.end,
          direction: direction,
        ),
        children: [first, second],
      );
      for (final query in QueryKind.values) {
        for (final (width, firstStart, secondStart, firstTop) in const [
          (100.0, 12, 58, 40),
          (76.0, 0, 46, 40),
          (75.0, 35, 45, 16),
          (100.0, 12, 58, 40),
        ]) {
          final result = computeLayout(tree, root, LayoutInput.tight(width: width, height: 60, query: query));
          final a = result[first].rect, b = result[second].rect;
          double start(LayoutRect rect) => direction == FlowDirection.ltr ? rect.x : width - rect.right;
          expect(result[root].runs, hasLength(width < 76 ? 2 : 1));
          expect((start(a), start(b)), (firstStart, secondStart));
          expect((a.y, b.y), (firstTop, 40));
        }
      }
    }
  });

  // The first run occupies 52 units including gaps of 4 and 8. It has
  // 36 units of spare width, and the two runs have 36 units of spare height.
  for (final (mode, starts, tops) in const [
    (AlignmentMode.start, [0, 14, 42, 0], [0, 26]),
    (AlignmentMode.end, [36, 50, 78, 48], [36, 62]),
    (AlignmentMode.center, [18, 32, 60, 24], [18, 44]),
    (AlignmentMode.spaceBetween, [0, 32, 78, 0], [0, 62]),
    (AlignmentMode.spaceAround, [6, 32, 72, 24], [9, 53]),
    (AlignmentMode.spaceEvenly, [9, 32, 69, 24], [12, 50]),
  ]) {
    final fallback = mode == AlignmentMode.start ? AlignmentMode.end : AlignmentMode.start;
    for (final (justify, overflowAlignment) in [(mode, null), (fallback, mode)]) {
      final property = overflowAlignment == null ? 'justify' : 'overflowAlignment';
      test('$property uses ${mode.name} on every run in both directions', () {
        final items = [
          box(10),
          box(20, wrap: const WrapChild(gapBefore: 4)),
          box(10),
          box(40, height: 10, wrap: const WrapChild(gapBefore: 0)),
        ];
        for (final direction in FlowDirection.values) {
          final root = tree.wrap(
            layout: WrapStyle(
              gap: 8,
              runGap: 6,
              direction: direction,
              justify: justify,
              overflowAlignment: overflowAlignment,
              alignContent: mode,
            ),
            children: items,
          );
          for (final query in QueryKind.values) {
            final layout = computeLayout(tree, root, LayoutInput.tight(width: 88, height: 72, query: query));
            final runs = layout[root].runs;
            expect(runs.map((run) => run.bounds.y), tops);
            expect(runs.map((run) => run.bounds.height), [20, 10]);
            expect(runs.first.children.map((child) => child.index), [0, 1, 2]);
            for (final (i, item) in items.indexed) {
              final rect = layout[item].rect;
              expect(direction == FlowDirection.ltr ? rect.x : 88 - rect.right, starts[i]);
              expect(rect.y, tops[i == 3 ? 1 : 0]);
            }
          }
        }
      });
    }
  }

  test('a single child is measured once and its run uses the final snapped edges', () {
    var calls = 0;
    final child = tree.leaf(
      measure: (offer) {
        calls++;
        expect((offer.x.min, offer.x.max, offer.y.max), (0, 32, double.infinity));
        return const Measurement(15, 10);
      },
    );
    final root = tree.wrap(
      style: const NodeStyle(padding: Edges.all(Dimension.px(2))),
      layout: const WrapStyle(justify: AlignmentMode.spaceEvenly, alignContent: AlignmentMode.spaceAround),
      children: [child],
    );
    for (final query in QueryKind.values) {
      calls = 0;
      final input = LayoutInput.tight(width: 36, height: 27, query: query);
      final result = computeLayout(tree, root, input, round: true);
      expect(calls, 1);
      final run = result[root].runs.single;
      for (final rect in [run.bounds, run.children.single.bounds, result[child].rect]) {
        expect((rect.x, rect.y, rect.width, rect.height), (11, 9, 15, 10));
      }
    }
  });

  test('alignment uses the constrained size and the full baseline height of each run', () {
    final a = box(20, height: 12, baseline: 10), b = box(20, height: 18, baseline: 4);
    final tail = box(30, height: 10);
    final root = tree.wrap(
      layout: const WrapStyle(
        gap: 4,
        runGap: 6,
        justify: AlignmentMode.end,
        align: AlignmentMode.baseline,
        alignContent: AlignmentMode.center,
      ),
      children: [a, b, tail],
    );
    LayoutResult layout(AxisOffer y) => computeLayout(tree, root, LayoutInput(x: const AxisOffer(max: 60), y: y));
    final roomy = layout(const AxisOffer(min: 60, max: 100));
    expect((roomy[root].rect.width, roomy[root].rect.height), (44, 60));
    expect((roomy[a].rect.y, roomy[b].rect.y, roomy[root].baseline), (10, 16, 20));
    expect((roomy[tail].rect.x, roomy[tail].rect.y), (14, 40));

    final short = layout(const AxisOffer(max: 30));
    expect(short[root].runs.first.bounds.y, 0);
    expect(short[tail].rect.y, 30);
    expect((short[root].rect.height, short[root].overflow.height), (30, 40));
  });

  test('partial fixed rows distribute unused space without resizing weighted spans', () {
    final wide = box(1, height: 10, wrap: const WrapChild(span: 2, flex: 2));
    final narrow = box(1);
    final root = tree.wrap(
      layout: const WrapStyle(columns: 4, gap: 4, justify: AlignmentMode.spaceBetween, alignContent: AlignmentMode.end),
      children: [wide, narrow],
    );
    final layout = computeLayout(tree, root, LayoutInput.tight(width: 112, height: 60));
    expect((layout[wide].rect.x, layout[wide].rect.y, layout[wide].rect.width), (0, 45, 64));
    expect((layout[narrow].rect.x, layout[narrow].rect.y, layout[narrow].rect.width), (92, 40, 20));
    expect(layout[root].runs.single.children.first.span, 2);
  });

  test('overflowAlignment applies to every partial fixed row without resizing weighted spans', () {
    final items = [
      box(1, wrap: const WrapChild(flex: 2)),
      box(1, wrap: const WrapChild(span: 2)),
      box(1, wrap: const WrapChild(span: 2)),
    ];
    final root = tree.wrap(
      layout: const WrapStyle(columns: 4, gap: 4, overflowAlignment: AlignmentMode.end),
      children: items,
    );
    for (final query in QueryKind.values) {
      final result = solve(root, 112, query: query);
      expect(result[root].runs.map((run) => run.children.length), [2, 1]);
      expect(items.map((item) => result[item].rect.width), [40, 44, 54]);
      expect(items.map((item) => result[item].rect.x), [24, 68, 58]);
    }
  });

  test('only visible children and runs share space with the overflow action', () {
    final items = [for (var i = 0; i < 4; i++) box(36)];
    final action = box(30, baseline: 8, wrap: const WrapChild(isOverflow: true, gapBefore: 8));
    for (final (expanded, overflowAlignment, firstX, actionX) in const [
      (false, null, 8, 52),
      (true, null, 7, 30),
      (false, AlignmentMode.end, 8, 52),
      (true, AlignmentMode.end, 14, 60),
    ]) {
      final root = tree.wrap(
        layout: WrapStyle(
          gap: 4,
          runGap: 4,
          maxRuns: 1,
          expanded: expanded,
          justify: AlignmentMode.center,
          overflowAlignment: overflowAlignment,
          alignContent: AlignmentMode.spaceBetween,
        ),
        children: [...items, action],
      );
      final result = computeLayout(tree, root, LayoutInput.tight(width: 90, height: 100));
      final runs = result[root].runs;
      expect(result[root].visibleCount, expanded ? 4 : 1);
      expect(runs.map((run) => run.bounds.y), expanded ? [0, 40, 80] : [0]);
      expect(result[items.first].rect.x, firstX);
      expect(runs.last.children.last.isOverflow, isTrue);
      expect(runs.last.children.last.bounds.x, actionX);
      expect(result[root].baselineChild, action);
      expect(result[root].baseline, expanded ? 88 : 8);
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
    final empty = tree.wrap(
      layout: const WrapStyle(justify: AlignmentMode.spaceBetween, alignContent: AlignmentMode.spaceAround),
      children: const [],
    );
    expect(solve(empty, 80)[empty].rect.height, 0);
    expect(computeLayout(tree, empty, LayoutInput.tight(width: 80, height: 50))[empty].runs, isEmpty);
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
