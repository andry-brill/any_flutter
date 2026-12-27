import 'package:any_layout_engine/any_layout_engine.dart';
import 'package:test/test.dart';

(double, double, double, double) _rect(LayoutRect rect) => (rect.x, rect.y, rect.width, rect.height);

void main() {
  test('placements keep source order, implicit rows and mirrored cell geometry with padding', () {
    final tree = LayoutTree();
    final auto = tree.leaf();
    final named = tree.leaf(
      style: const NodeStyle(
        width: Dimension.px(8),
        height: Dimension.px(6),
        cell: Cell(area: 'title', justify: AlignmentMode.center, align: AlignmentMode.end),
        margin: Edges(bottom: Dimension.px(1)),
      ),
    );
    final action = tree.leaf(style: const NodeStyle(cell: Cell(rowStart: 1, columnStart: 3, rowSpan: 2)));
    for (final direction in FlowDirection.values) {
      final grid = tree.grid(
        style: const NodeStyle(padding: Edges.all(Dimension.px(3))),
        layout: GridStyle(
          columns: const [Track.px(20), Track.px(30), Track.px(10)],
          areas: const ['title title .'],
          autoRows: const Track.px(16),
          rowGap: 4,
          columnGap: 2,
          direction: direction,
        ),
        children: [auto, named, action],
      );
      final result = computeLayout(tree, grid, const LayoutInput());
      final cells = result[grid].placements;
      expect(cells.map((p) => (p.index, p.row, p.column, p.rowSpan, p.columnSpan)), [
        (0, 2, 1, 1, 1),
        (1, 1, 1, 1, 2),
        (2, 1, 3, 2, 1),
      ]);
      final rtl = direction == FlowDirection.rtl;
      expect(_rect(cells[0].cellBounds), (rtl ? 47 : 3, 23, 20, 16));
      expect(_rect(cells[1].cellBounds), (rtl ? 15 : 3, 3, 52, 16));
      expect(_rect(cells[1].bounds), (rtl ? 37 : 25, 12, 8, 6));
      expect(_rect(cells[2].cellBounds), (rtl ? 3 : 57, 3, 10, 36));
      expect(cells[1].bounds, same(result[named].rect));
      expect(result[named].placements, isEmpty);
      expect(cells.clear, throwsUnsupportedError);
    }
  });

  test('placement edges snap in absolute coordinates and remain stable over a resize', () {
    final tree = LayoutTree();
    final item = tree.leaf();
    final grid = tree.grid(
      layout: GridStyle(columns: const [Track.fr(1), Track.fr(1)], rows: const [Track.px(7.4)]),
      children: [item],
    );
    final outer = tree.grid(
      style: const NodeStyle(padding: Edges.all(Dimension.px(.3))),
      children: [grid],
      layout: GridStyle(columns: const [Track.fr(1)]),
    );
    LayoutResult solve(double w) =>
        computeLayout(tree, outer, LayoutInput(x: AxisOffer.tight(w)), round: true, pixelRatio: 2);
    final before = solve(21.2)[grid].placements.single;
    final after = solve(41.2)[grid].placements.single;
    expect(_rect(before.cellBounds), _rect(before.bounds));
    expect(_rect(before.cellBounds), (0, 0, 10, 7));
    expect(after.cellBounds.width, 20);
  });

  test('first grid baseline follows the first occupied row and logical column in either direction', () {
    final tree = LayoutTree();
    Object item(int row, int column, double baseline, {AlignmentMode? align}) => tree.leaf(
      style: NodeStyle(
        cell: Cell(rowStart: row, columnStart: column, align: align),
      ),
      measure: (input) => Measurement(10, 20, baseline: input.baseline == null ? null : baseline),
    );
    final laterRow = item(3, 1, 18, align: AlignmentMode.baseline),
        laterColumn = item(2, 2, 14),
        firstCell = item(2, 1, 6);
    for (final direction in FlowDirection.values) {
      final grid = tree.grid(
        layout: GridStyle(
          columns: const [Track.px(20), Track.px(20)],
          autoRows: const Track.px(24),
          direction: direction,
        ),
        children: [laterRow, laterColumn, firstCell],
      );
      for (final query in QueryKind.values) {
        final result = computeLayout(tree, grid, LayoutInput(query: query, baseline: BaselineKind.alphabetic));
        expect(result[firstCell].rect.y, 24);
        expect(result[grid].baseline, 30);
        expect(result[grid].baselineChild, firstCell);
      }
    }
  });
  for (final alignSecond in [false, true]) {
    test(
      alignSecond
          ? 'a baseline-aligned second cell supplies the first row baseline'
          : 'two ordinary cells in one row keep the first baseline at 18',
      () {
        final tree = LayoutTree();
        final first = tree.leaf(measure: (_) => const Measurement(20, 24, baseline: 18));
        final second = tree.leaf(
          style: NodeStyle(cell: Cell(align: alignSecond ? AlignmentMode.baseline : null)),
          measure: (_) => const Measurement(20, 24, baseline: 6),
        );
        final grid = tree.grid(
          layout: GridStyle(columns: const [Track.px(20), Track.px(20)], rows: const [Track.px(24)]),
          children: [first, second],
        );
        for (final query in QueryKind.values) {
          final result = computeLayout(tree, grid, LayoutInput(query: query, baseline: BaselineKind.alphabetic));
          expect(result[grid].baseline, alignSecond ? 6 : 18);
          expect(result[grid].baselineChild, alignSecond ? second : first);
        }
      },
    );
  }
  test('a first grid cell without a text baseline contributes its bottom edge', () {
    final tree = LayoutTree();
    final text = tree.leaf(
      style: const NodeStyle(cell: Cell(columnStart: 2, rowStart: 1)),
      measure: (_) => const Measurement(10, 20, baseline: 18),
    );
    final icon = tree.leaf(
      style: const NodeStyle(height: Dimension.px(12), cell: Cell(columnStart: 1, rowStart: 1)),
    );
    final grid = tree.grid(children: [text, icon]);
    for (final query in QueryKind.values) {
      final result = computeLayout(tree, grid, LayoutInput(query: query, baseline: BaselineKind.alphabetic));
      expect(result[grid].baseline, 12);
      expect(result[grid].baselineChild, icon);
    }
  });
  test('item percentage margins resolve against the inline extent of the grid area', () {
    final tree = LayoutTree();
    final child = tree.leaf(
      style: NodeStyle(
        cell: Cell(columnStart: 2),
        margin: Edges(start: Dimension.percent(.1), end: Dimension.percent(.1)),
      ),
    );
    final root = tree.grid(
      layout: GridStyle(columns: [Track.px(60), Track.px(40)]),
      children: [child],
    );
    final r = computeLayout(tree, root, LayoutInput.tight(width: 100, height: 20));
    expect(r[child].rect.x, 64);
    expect(r[child].rect.width, 32);
  });
  test('sparse and dense filling are transposes for column flow', () {
    for (final flow in GridFlow.values) {
      final column = flow == GridFlow.column || flow == GridFlow.columnDense;
      final dense = flow == GridFlow.columnDense || flow == GridFlow.rowDense;
      final t = LayoutTree();
      Object item(int span) => t.leaf(
        style: NodeStyle(
          cell: Cell(columnSpan: column ? 1 : span, rowSpan: column ? span : 1),
        ),
      );
      final a = item(2), b = item(2), c = item(1);
      final repeated = [
        Track.repeat(3, [Track.px(10)]),
      ];
      final root = t.grid(
        layout: GridStyle(
          flow: flow,
          columns: column ? [] : repeated,
          rows: column ? repeated : [],
          autoColumns: Track.px(10),
          autoRows: Track.px(10),
        ),
        children: [a, b, c],
      );
      final r = computeLayout(t, root, const LayoutInput());
      expect(column ? r[c].rect.x : r[c].rect.y, dense ? 0 : 10);
      expect(column ? r[c].rect.y : r[c].rect.x, 20);
    }
  });
  test('a missing named area sizes its implicit cell to its content', () {
    for (final width in [0.0, 12.0]) {
      final tree = LayoutTree();
      final present = tree.leaf(
        style: const NodeStyle(cell: Cell(area: 'present')),
      );
      final missing = tree.leaf(
        style: const NodeStyle(cell: Cell(area: 'missing')),
        measure: (input) => Measurement(input.x.constrain(width), input.y.constrain(10)),
      );
      final grid = tree.grid(
        layout: GridStyle(areas: ['present'], columns: [Track.px(40)], rows: [Track.px(20)]),
        children: [present, missing],
      );
      for (final query in QueryKind.values) {
        final result = computeLayout(tree, grid, LayoutInput.tight(width: 40, height: 20, query: query));
        expect(result[grid].columns, [40, 0, width]);
        expect(result[grid].rows, [20, 0, 10]);
        expect(_rect(result[present].rect), (0, 0, 40, 20));
        expect(_rect(result[missing].rect), (40, 20, width, 10));
      }
    }
  });
  test('two missing named areas overlap while an ordinary child takes the first cell', () {
    final tree = LayoutTree();
    Object named(String name, double width, double height) => tree.leaf(
      style: NodeStyle(cell: Cell(area: name)),
      measure: (input) => Measurement(input.x.constrain(width), input.y.constrain(height)),
    );
    final first = named('sidebar', 12, 7), second = named('footer', 6, 10), ordinary = tree.leaf();
    final grid = tree.grid(
      layout: GridStyle(columns: [Track.px(40)], rows: [Track.px(20)]),
      children: [first, second, ordinary],
    );
    final result = computeLayout(tree, grid, LayoutInput.tight(width: 40, height: 20));
    expect(_rect(result[first].rect), (40, 20, 12, 10));
    expect(_rect(result[second].rect), (40, 20, 12, 10));
    expect(_rect(result[ordinary].rect), (0, 0, 40, 20));
  });
  test('a missing named area stays anchored to an empty explicit grid when another item extends it', () {
    final tree = LayoutTree();
    final distant = tree.leaf(style: const NodeStyle(cell: Cell(columnStart: 5, rowStart: 4)));
    final missing = tree.leaf(
      style: const NodeStyle(cell: Cell(area: 'missing')),
    );
    final grid = tree.grid(
      layout: GridStyle(autoColumns: Track.px(8), autoRows: Track.px(6)),
      children: [distant, missing],
    );
    final result = computeLayout(tree, grid, const LayoutInput());
    expect(_rect(result[distant].rect), (32, 18, 8, 6));
    expect(_rect(result[missing].rect), (8, 6, 8, 6));
  });
  test('named placement uses template edge lines before the first implicit line', () {
    final tree = LayoutTree();
    Object item(String name) => tree.leaf(
      style: NodeStyle(cell: Cell(area: name)),
    );
    final start = item('main-panel-start'), end = item('main-panel-end'), missing = item('missing');
    final grid = tree.grid(
      layout: GridStyle(
        areas: ['. main-panel main-panel', '. main-panel main-panel'],
        columns: [Track.px(10), Track.px(20)],
        rows: [Track.px(7), Track.px(11)],
        autoColumns: Track.px(8),
        autoRows: Track.px(6),
      ),
      children: [start, end, missing],
    );
    final result = computeLayout(tree, grid, const LayoutInput());
    expect(_rect(result[start].rect), (10, 0, 20, 7));
    expect(_rect(result[end].rect), (38, 18, 8, 6));
    expect(_rect(result[missing].rect), (46, 24, 8, 6));
  });
  test('negative implicit lines, explicit overlap, named areas and invalid rectangle', () {
    final t = LayoutTree(),
        left = t.leaf(style: NodeStyle(cell: Cell(columnStart: -4, rowStart: 1))),
        title = t.leaf(
          style: NodeStyle(cell: Cell(area: 'title')),
        ),
        overlay = t.leaf(
          style: NodeStyle(cell: Cell(area: 'title')),
        );
    final root = t.grid(
      layout: GridStyle(
        areas: ['title title', 'a b'],
        columns: [Track.px(10), Track.px(10)],
        autoColumns: Track.px(5),
        autoRows: Track.px(8),
      ),
      children: [left, title, overlay],
    );
    final r = computeLayout(t, root, const LayoutInput());
    expect(r[left].rect.x, 0);
    expect(r[title].rect.x, 5);
    expect(r[title].rect.width, 20);
    expect(r[overlay].rect.x, 5);
    final bad = t.grid(
      layout: GridStyle(areas: ['a a', 'a .']),
      children: [],
    );
    expect(() => computeLayout(t, bad, const LayoutInput()), throwsArgumentError);
  });
}
